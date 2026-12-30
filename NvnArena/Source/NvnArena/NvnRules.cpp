#include "NvnRules.h"
#include <set>

namespace nvn {
const Spell &spell(int k) {
    // ID gaps belong to unreachable skills. NONE is the basic attack.
    static const auto table = [] {
        array<Spell, 47> t{};
        t[Cleave] = {"顺势斩", Self, 300, 7, .45, 0, 0, 300};
        t[PowerHit] = {"强力斩", Self, 0, 6, 0, 0, 6};
        t[Wind] = {"回气", Self, 0, 12, 0, 1};
        t[Haste] = {"疾风斩", Self, 0, 11, 0, 2, 5};
        t[Grease] = {"油腻术", Ground, 750, 9, .35, 0, 5, 240, Reflex, 1};
        t[Magic] = {"魔法飞弹", Enemy, 800, 6, .2, 2};
        t[Enlarge] = {"变巨术", Friend, 600, 12, .3, 2, 7};
        t[Net] = {"捕获网", Enemy, 600, 9, .2, 0, 2.5};
        t[Dart] = {"毒镖", Enemy, 700, 7, .15, 0, 0, 0, Fort};
        t[LayHands] = {"圣疗", Friend, 165, 10, .3, 2};
        t[DivineSmite] = {"至圣斩", Enemy, 150, 6, .32, 2};
        t[SmiteEvil] = {"辟邪斩", Enemy, 800, 12, .55};
        t[Charge] = {"炽锋突进", Enemy, 370, 8, .15, 0, 4};
        t[Mutagen] = {"突变剂", Self, 0, 8, 0, 2, 4};
        t[Overload] = {"过载", Self, 0, 14, 0, 1};
        t[Dance] = {"利刃之舞", Ground, 410, 7, .15, 0, 0, 240, Reflex};
        t[Hook] = {"追影刃", Enemy, 580, 9, .12, 0, 3};
        t[Veil] = {"疾风步", Self, 0, 11, 0, 0, 4};
        t[Mine] = {"地雷", Ground, 450, 5, .16, 0, 20, 155, Reflex};
        t[Frost] = {"冷冻射线", Enemy, 680, 3, .18};
        t[Web] = {"蛛网术", Ground, 720, 10, .3, 2, 4, 180, Reflex, 2};
        t[Invis] = {"隐形术", Friend, 540, 10, .25, 2, 5};
        t[Sleet] = {"雪雨暴", Ground, 800, 12, .45, 1, 5, 260, Reflex, 3};
        t[Phantasm] = {"魅影杀手", Enemy, 660, 12, .5, 1, 0, 0, Will, 3};
        t[Shield] = {"护盾术", Self, 0, 7, 0, 2, 2};
        t[Sleep] = {"睡眠术", Ground, 650, 10, .3, 2, 2, 170};
        t[FalseLife] = {"虚假生命", Self, 0, 9, 0, 2};
        t[Armor] = {"法师护甲", Friend, 600, 12, .2, 1, 8};
        t[Burn] = {"燃烧之手", Ground, 280, 6, .2, 0, 0, 0, Reflex, 1};
        t[Thunder] = {"雷鸣波", Self, 235, 7, .15, 0, 0, 235, Fort, 1};
        t[Decoy] = {"无声幻影", Ground, 520, 8, .25, 0, 2, 190, Will, 1};
        t[Mist] = {"迷踪步", Ground, 460, 8, 0, 2};
        t[Mirror] = {"镜影术", Self, 0, 10, 0, 2, 6};
        t[Dark] = {"黑暗术", Ground, 650, 10, .3, 2, 4, 185};
        t[Counter] = {"法术反制", Enemy, 660, 9, 0, 1};
        t[Fireball] = {"火球术", Ground, 760, 12, .55, 1, 0, 220, Reflex, 3};
        t[Quicken] = {"加速术", Friend, 620, 12, .3, 1, 4};
        t[Dispel] = {"解除魔法", Enemy, 660, 10, .15, 2};
        return t;
    }();
    static const Spell basic{"普攻"}, empty{};
    return k == None ? basic : (k >= 0 && k <= Dispel ? table[k] : empty);
}
Card member(int face) {
    Card c;
    c.face = face;
    if (face < 0 || face >= 16)
        return c;
    constexpr Scores presets[] = {
        {16, 14, 14, 10, 12, 8}, {8, 14, 14, 16, 12, 10}, {12, 16, 14, 8, 14, 10}, {16, 12, 14, 8, 10, 14}};
    constexpr int branch[] = {Heavy, Master, Slayer, Light};
    c.role = Careers[face / 4];
    c.branch = branch[face / 4];
    c.scores = presets[face / 4];
    return c;
}
Teams defaults(int size) {
    Teams teams;
    if (size >= 1 && size <= 8)
        for (int side = 0; side < 2; ++side)
            for (int i = 0; i < size; ++i)
                teams[side].push_back(member((i % 3) * 4 + (i / 3 + side) % 4));
    return teams;
}
bool valid(const Card &c) {
    constexpr int roles[] = {Warrior, Warrior, Paladin, Ranger, Ranger, Mage, Mage};
    if (c.face < 0 || c.face >= 16 || c.role != Careers[c.face / 4] || c.branch < 0 || c.branch > Shadow ||
        roles[c.branch] != c.role || c.level < 1 || c.level > 6 || c.race < 0 || c.race > 3 || c.prey < 0 ||
        c.prey > 3 || c.agent < Str || c.agent > Con)
        return false;
    int total = 0;
    for (int x : c.scores) {
        if (x < 8 || x > 18)
            return false;
        total += x;
    }
    for (int x : c.book)
        if (x < 0 || x > 3)
            return false;
    std::set<int> feats;
    for (int x : c.feats)
        if (x < 0 || x > ColdWard || !feats.insert(x).second)
            return false;
    for (const auto &[slot, value] : c.equipment)
        if ((slot != "armor" && slot != "helmet" && slot != "weapon" && slot != "shield") ||
            value.size() > 720 || value.find_first_of("\r\n\0", 0, 3) != string::npos)
            return false;
    return total == 74;
}
bool valid(const Teams &teams) {
    if (teams[0].empty() || teams[0].size() > 8 || teams[0].size() != teams[1].size())
        return false;
    for (const auto &side : teams)
        for (const auto &c : side)
            if (!valid(c))
                return false;
    return true;
}
std::optional<Stats> derive(const Card &c) {
    if (!valid(c))
        return {};
    Stats s;
    int r = s.role = c.role, l = s.level = c.level;
    s.scores = c.scores;
    auto mod = [&](int i) { return modifier(c.scores[i]); };
    s.branch = l >= 2 ? c.branch : None;
    s.feats.assign(c.feats.begin(), c.feats.begin() + l / 2);
    auto feat = [&](int i) { return contains(s.feats, i); };
    s.mainMod = mod(r == Mage ? Intellect : r == Ranger ? Dex : Str);
    s.con = mod(Con);
    s.bab = r == Mage ? l / 2 : l;
    s.bonus = s.bab + mod(one(r, {Mage, Ranger}) ? Dex : Str);
    s.baseAc = (r == Paladin ? 18 : r == Warrior ? 14 : r == Mage ? 10 : 11) + mod(Dex);
    s.maxHp = s.hp = (r == Paladin   ? 88
                      : r == Warrior ? 96
                      : r == Mage    ? 54
                                     : 68) +
                     8 * (s.con - 2) + 2 * l * feat(Tough);
    s.crit = 20 - (s.branch == Heavy) - feat(Improved);
    if (s.branch == Mutant)
        s.resists[Poison] = 50;
    if (feat(FireWard))
        s.resists[Fire] = 25;
    if (feat(ColdWard))
        s.resists[Cold] = 25;
    for (int i = 0; i < 3; ++i) {
        bool good = i == Fort ? r != Mage : i == Reflex ? r == Ranger : one(r, {Mage, Paladin});
        s.saves[i] = (good ? 2 + l / 2 : l / 3) +
                     mod(i == Fort     ? Con
                         : i == Reflex ? Dex
                                       : Wis) +
                     (r == Paladin ? std::max(0, mod(Cha)) : 0) + 2 * feat(Fortitude + i);
    }
    for (int i = 0; i < direct(r, l); ++i)
        s.skills.push_back(Paths[c.branch][i]);
    if (r == Mage)
        for (int i = 0; i < 4; ++i)
            if (l >= BookLevel[i])
                s.skills.push_back(Book[i][c.book[i]]);
    for (int k : s.skills)
        if (spell(k).uses)
            s.uses[k] = spell(k).uses;
    return s;
}
Result damage(const vector<Part> &parts, const array<int, 12> &resist, bool critical, bool half) {
    constexpr const char *names[] = {"挥砍", "穿刺", "钝击", "火焰", "寒冷", "闪电",
                                     "酸蚀", "毒素", "力场", "雷鸣", "心灵", "神圣"};
    Result out;
    for (auto [type, n] : parts) {
        int raw = std::max(0, n) * (critical ? 2 : 1) / (half ? 2 : 1);
        int rate = type == Holy ? 0 : std::clamp(resist[type], 0, 100), blocked = raw * rate / 100;
        out.amount += raw - blocked;
        out.prevented += blocked;
        if (!out.label.empty())
            out.label += "+";
        out.label += names[type] + to_string(raw - blocked);
        if (rate)
            out.label += "(抗" + to_string(rate) + "%)";
    }
    return out;
}
} // namespace nvn
