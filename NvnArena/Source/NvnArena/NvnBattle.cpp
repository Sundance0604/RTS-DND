#include "NvnBattle.h"
#include <cstdio>

namespace nvn {
constexpr uint64_t Increment = 1442695040888963407ULL * 2 + 1;
Battle::Battle() {
    configure({defaults()});
}
bool Battle::configure(const Config &config) {
    if (config.version != Version || config.stepSeconds != Dt || !valid(config.teams))
        return false;
    teams = config.teams;
    match = config.match;
    size = int(teams[0].size());
    round = 0;
    scores = {};
    carry = 0;
    commandSeq = eventSeq = 0;
    submitted.clear();
    events.clear();
    fixed.clear();
    fixedIndex = 0;
    badDice = false;
    randomState = Increment + config.seed;
    random32();
    newRound();
    return true;
}
void Battle::newRound() {
    units.clear();
    shots.clear();
    zones.clear();
    history.clear();
    ++round;
    paused = true;
    winner = None;
    elapsed = 0;
    step = 0;
    restart = 0;
    nextAI = 1.8;
    carry = 0;
    zoneSeq = 0;
    for (int side = 0; side < 2; ++side)
        for (int i = 0; i < size; ++i) {
            Fighter f;
            f.card = teams[side][i];
            static_cast<Stats &>(f) = *derive(f.card);
            f.side = side;
            f.id = side * size + i;
            for (int k : f.skills)
                f.cd[k] = 0;
            float sign = side ? -1.f : 1.f;
            f.facing = {sign, 0};
            int depth = f.role == Warrior ? 310 : f.role == Mage ? 475 : f.role == Paladin ? 300 : 375;
            f.pos = {-sign * depth, float((size - 1) * .5 - i) * 192};
            if (size >= 5) {
                int rank = i % 2, count = (size + 1 - rank) / 2;
                f.pos = {-sign * (295 + rank * 235),
                         float(((count - 1) * .5 - i / 2) * 245 + (rank - .5) * 92)};
            }
            units.push_back(std::move(f));
        }
}
uint32_t Battle::random32() {
    uint64_t old = randomState;
    randomState = old * 6364136223846793005ULL + Increment;
    uint32_t value = uint32_t(((old >> 18) ^ old) >> 27), rot = uint32_t(old >> 59);
    return (value >> rot) | (value << ((-int(rot)) & 31));
}
int Battle::dice(int count, int sides) {
    int total = 0;
    for (int i = 0; i < count; ++i) {
        uint32_t bound = uint32_t(sides), threshold = (0u - bound) % bound, value;
        do {
            value = random32();
        } while (value < threshold);
        int result = 1 + int(value % bound);
        if (!fixed.empty()) {
            if (fixedIndex >= fixed.size() || fixed[fixedIndex] < 1 || fixed[fixedIndex] > sides)
                badDice = true;
            else
                result = fixed[fixedIndex];
        }
        ++fixedIndex;
        total += result;
        emit("dice", None, None, None, {}, {}, to_string(sides), result);
    }
    return total;
}
void Battle::emit(string kind, int actor, int skill, int target, std::optional<Vec> origin,
                  std::optional<Vec> point, string detail, std::optional<int> amount) {
    events.push_back({match, step, ++eventSeq, round, std::move(kind), actor, skill, target, origin, point,
                      std::move(detail), amount});
}
void Battle::cue(string kind, const Fighter &f, string detail, int k, std::optional<int> amount) {
    emit(std::move(kind), f.id, k, None, {}, f.pos, std::move(detail), amount);
}
void Battle::record(const Fighter &f, const Fighter &b, int k, string detail) {
    auto tag = [&](int id) { return (id < size ? "蓝" : "红") + to_string(id % size + 1); };
    char time[32];
    std::snprintf(time, sizeof time, "%04.1f  ", elapsed);
    history.insert(history.begin(), time + tag(f.id) + "→" + tag(b.id) + "  " + spell(k).name + "  " + detail);
    if (history.size() > 40)
        history.pop_back();
    emit("log", f.id, k, b.id, f.pos, b.pos, std::move(detail));
}
bool Battle::alive(int id) const {
    return id >= 0 && id < int(units.size()) && units[id].hp > 0;
}
bool Battle::enemy(const Fighter &f, int id) const {
    if (!alive(id))
        return false;
    const auto &b = units[id];
    if (b.side == f.side || b.hidden())
        return false;
    for (const auto &z : zones)
        if (z.kind == Dark && (z.pos.dist(f.pos) <= 185) != (z.pos.dist(b.pos) <= 185) &&
            f.pos.dist(b.pos) > 165)
            return false;
    return true;
}
bool Battle::targetOK(const Fighter &f, int k, int t) const {
    if (k == Overload)
        return f.has(Mutagen) && !f.has(Overload);
    if (spell(k).aim == Enemy) {
        if (k == Dispel && alive(t) && units[t].hidden())
            return units[t].side != f.side && f.pos.dist(units[t].pos) <= spell(k).range;
        if (!enemy(f, t))
            return false;
        if (k == Counter)
            return units[t].role == Mage && units[t].preparing != None;
        if (k == Hook && f.has(Hook))
            return t == f.hookTarget;
        return k != SmiteEvil || t != f.marked;
    }
    if (spell(k).aim == Friend)
        return alive(t) && units[t].side == f.side && (k != LayHands || units[t].hp < units[t].maxHp);
    return k != Wind || f.hp < f.maxHp;
}
string Battle::error(const Fighter &f, const Order &o) const {
    if (winner != None)
        return "战斗已结束";
    if (f.hp <= 0)
        return "无法控制该单位";
    if (!o.pos.finite())
        return "非法坐标";
    int k = o.skill, t = o.target;
    if (o.action == "cast") {
        if (!f.cd.contains(k))
            return "未装备该技能";
        if (f.uses.contains(k) && f.uses.at(k) <= 0)
            return "本战使用次数已耗尽";
        if (f.has(Net) && movement(k))
            return "束缚中无法位移";
        if (k == Overload && !f.has(Mutagen))
            return "先激活突变剂";
        if (!f.available(k)) {
            char seconds[32];
            std::snprintf(seconds, sizeof seconds, "%.1f", f.cd.at(k));
            return string(spell(k).name) + " 冷却还剩 " + seconds + " 秒";
        }
        if (k == SmiteEvil && t >= 0 && t == f.marked)
            return "已标记该敌人";
        if (!targetOK(f, k, t))
            return "目标无效或生命已满";
    } else if (o.action == "attack") {
        if (!enemy(f, t))
            return "攻击目标已失效";
    } else if (o.action == "follow") {
        if (f.id == t || !alive(t))
            return "跟随目标无效";
    } else if (o.action != "move" && o.action != "advance" && o.action != "hold" && o.action != "stop")
        return "未知动作";
    return {};
}
string Battle::clear(const Ids &ids) {
    for (int i : ids)
        if (i < 0 || i >= size)
            return "无法控制该单位";
    for (int i : ids) {
        units[i].pending.clear();
        submitted.push_back({match, step, ++commandSeq, i, {"clear"}, false, round});
    }
    return {};
}
string Battle::submit(const Command &cmd) {
    if (cmd.match != match || cmd.round != round || cmd.step != step || cmd.sequence != commandSeq + 1)
        return "对局、回合、步号或序号不匹配";
    if (cmd.order.action == "clear")
        return clear({cmd.actor});
    return submit(vector<Plan>{{cmd.actor, {cmd.order}}}, cmd.append);
}
static bool persistent(const Order &o) {
    return o.action == "hold" || o.action == "stop" || o.action == "follow" || o.action == "advance";
}
string Battle::submit(const vector<Plan> &plans, bool append) {
    if (plans.empty())
        return "没有匹配单位";
    Ids seen;
    for (const auto &[id, orders] : plans) {
        if (id < 0 || id >= size || !alive(id) || orders.empty() || contains(seen, id))
            return "无法控制该单位";
        seen.push_back(id);
        const auto &f = units[id];
        bool later = append && f.busy();
        if (later && !f.pending.empty() && persistent(f.pending.back()))
            return "队尾是持续指令";
        if (orders.size() + (later ? 1 + f.pending.size() : 0) > MaxPlan)
            return "每人最多安排 12 步";
        for (const auto &o : orders) {
            if (&o != &orders.back() && persistent(o))
                return "持续指令只能放在队尾";
            auto issue = error(f, o);
            if (issue.empty())
                continue;
            // Deferred steps may depend on earlier healing, mutation or cooldown expiry.
            if (o.action != "cast" || (!later && &o == &orders.front()) || winner != None || !o.pos.finite() ||
                !f.cd.contains(o.skill))
                return issue;
            auto aim = spell(o.skill).aim;
            if ((aim == Enemy || aim == Friend) &&
                (!alive(o.target) || units[o.target].side != int(aim == Enemy)))
                return issue;
        }
    }
    for (const auto &[id, orders] : plans) {
        auto &f = units[id];
        bool later = append && f.busy();
        for (auto &o : orders) {
            submitted.push_back({match, step, ++commandSeq, id, o, later, round});
            if (later)
                f.pending.push_back(o);
            else
                dispatch(f, o);
            later = true;
        }
    }
    return {};
}
void Battle::dispatch(Fighter &f, Order o, bool continuing) {
    if (!continuing)
        f.pending.clear();
    if (o.action == "cast" && one(o.skill, {Mist, Dance}))
        o.pos = f.pos + (o.pos - f.pos).limit(spell(o.skill).range);
    if (o.action == "attack" && f.order.action == "attack" && f.order.target == o.target)
        return;
    f.moveTime = 0;
    o.pos = o.pos.limit();
    f.order = o;
    f.queued = paused || f.stun > 0 || f.has(Sleep);
    if (!f.queued)
        apply(f);
}
void Battle::apply(Fighter &f) {
    f.queued = false;
    if (f.preparing == Cleave && f.order.action == "move")
        return;
    f.preparing = None;
    if (f.order.action == "cast" && one(f.order.skill, {PowerHit, Haste, Wind}) && f.recovery <= 0)
        return;
    if (f.order.action != "attack" || f.order.target != f.victim)
        f.cancel();
}
void Battle::progress(Fighter &f) {
    if (f.order.action == "attack" && !enemy(f, f.order.target))
        f.reset();
    if (f.order.action == "move" && !f.has(Net)) {
        f.moveTime += Dt;
        if (f.pos.dist(f.order.pos) <= Spacing + 28 && !freeAt(f, f.order.pos))
            f.reset();
        else if (f.moveTime >= 10) {
            f.reset();
            emit("skipped", f.id, None, None, {}, {}, "移动受阻");
        }
    }
    if (!f.order.action.empty() || f.preparing != None || f.recovery > 0)
        return;
    while (!f.pending.empty()) {
        auto o = f.pending.front();
        f.pending.erase(f.pending.begin());
        auto issue = error(f, o);
        if (issue.empty()) {
            dispatch(f, o, true);
            return;
        }
        emit("skipped", f.id, o.skill, o.target, {}, o.pos, issue);
    }
}
void Battle::act(Fighter &f) {
    f.velocity = {};
    if (f.hp <= 0) {
        f.deadTime += Dt;
        return;
    }
    for (auto &item : f.cd) {
        item.second -= Dt;
        if (item.second < Eps)
            item.second = 0;
    }
    f.pose = std::max(0., f.pose - Dt);
    f.flash = std::max(0., f.flash - Dt);
    f.slow = std::max(0., f.slow - Dt);
    f.swing -= Dt * (f.has(Haste) ? 1.5 : 1) * (f.has(Quicken) ? 1.3 : 1);
    if (f.swing < Eps)
        f.swing = 0;
    if (f.stun > 0) {
        f.stun = std::max(0., f.stun - Dt);
        return;
    }
    if (f.has(Sleep))
        return;
    if (f.has(Decoy)) {
        walk(f, f.lure);
        return;
    }
    f.motionAge += Dt;
    if (f.queued)
        apply(f);
    if (!f.pending.empty()) {
        if (f.preparing == None && f.order.action.empty() && f.recovery > 0) {
            f.recovery = std::max(0., f.recovery - Dt);
            return;
        }
        progress(f);
    }
    auto &o = f.order;
    if (f.preparing != None) {
        f.remaining -= Dt;
        if (f.preparing == Cleave && o.action == "move")
            walk(f, o.pos);
        if (f.remaining <= Eps)
            execute(f, f.preparing, f.aimId, f.aim, true);
        return;
    }
    if (o.action == "cast") {
        if (!f.has(Net) || !movement(o.skill))
            execute(f, o.skill, o.target, o.pos, false);
        return;
    }
    if (f.has(Net))
        return;
    if (o.action == "move" || o.action == "follow") {
        if (o.action == "follow") {
            if (!alive(o.target)) {
                f.reset();
                return;
            }
            o.pos = units[o.target].pos;
            if (f.pos.dist(o.pos) <= 160)
                return;
        }
        if (f.pos.dist(o.pos) <= 30)
            f.reset();
        else
            walk(f, o.pos, o.target);
        return;
    }
    if (o.action != "stop")
        attack(f);
}
void Battle::tick() {
    if (paused)
        return;
    if (winner != None) {
        if (autoNext && (restart -= Dt) <= Eps)
            newRound();
        return;
    }
    elapsed += Dt;
    ++step;
    std::erase_if(zones, [&](auto &z) { return z.end <= elapsed + Eps; });
    for (auto &f : units)
        if (f.hp > 0)
            status(f);
    projectiles();
    for (auto &f : units)
        act(f);
    separate();
    if (elapsed + Eps >= nextAI) {
        nextAI += 1;
        tactics(1);
        if (autoBlue)
            tactics(0);
    }
    bool living[2] = {};
    for (auto &f : units)
        if (f.hp > 0)
            living[f.side] = true;
    if (!living[0] || !living[1]) {
        winner = living[0] ? 0 : living[1] ? 1 : 2;
        if (winner < 2)
            ++scores[winner];
        restart = 8;
        emit("result", None, None, None, {}, {}, {}, winner);
    }
}
void Battle::advance(double seconds) {
    if (paused || !std::isfinite(seconds) || seconds <= 0)
        return;
    carry += seconds;
    while (carry + 1.e-12 >= Dt) {
        carry -= Dt;
        tick();
        if (paused || (winner != None && !autoNext)) {
            carry = 0;
            break;
        }
    }
}
} // namespace nvn
