#include "NvnTactics.h"
#include <charconv>
#include <sstream>
namespace nvn {
namespace {
string trim(const string &text) {
    auto a = text.find_first_not_of(" \r\n\t");
    return a == string::npos ? "" : text.substr(a, text.find_last_not_of(" \r\n\t") - a + 1);
}
vector<string> split(const string &text, char sep) {
    vector<string> result;
    size_t start = 0;
    for (;;) {
        auto end = text.find(sep, start);
        result.push_back(trim(text.substr(start, end - start)));
        if (end == string::npos)
            return result;
        start = end + 1;
    }
}
string head(const string &text) {
    return text.substr(0, text.find(' '));
}
string tail(const string &text) {
    return trim(text.substr(head(text).size()));
}
bool action(const string &text) {
    for (auto op : {"move", "attack", "advance", "cast", "follow", "stop", "hold", "queue", "clear"})
        if (head(text) == op)
            return true;
    return false;
}
int ability(const Fighter &f, const string &key) {
    const string keys = "qwer";
    auto index = keys.find(key);
    if (key.size() == 1 && index < size_t(direct(f.role, f.level)))
        return f.skills[index];
    if (key.size() == 3 && key[0] == 'f') {
        auto row = keys.find(key[1]), col = keys.find(key[2]);
        if (row < 4 && col < 4 && f.role == Mage && contains(f.skills, Book[row][col]))
            return Book[row][col];
    }
    static const map<string, int> names = {
        {"cleave", Cleave}, {"power", PowerHit}, {"wind", Wind},          {"haste", Haste},
        {"grease", Grease}, {"magic", Magic},    {"enlarge", Enlarge},    {"net", Net},
        {"dart", Dart},     {"lay", LayHands},   {"divine", DivineSmite}, {"smite", SmiteEvil}};
    for (int k : f.skills)
        if (key == spell(k).name || (names.contains(key) && names.at(key) == k))
            return k;
    return None;
}
constexpr const char *Roles[] = {"战士", "法师", "", "", "圣武士", "游侠"};
struct Parser {
    const Snapshot &s;
    Ids selected;
    Vec cursor;
    string issue;
    Ids fail(string text) {
        issue = text;
        return {};
    }
    string tag(int id) const { return (id < s.size ? "蓝" : "红") + to_string(id % s.size + 1); }
    Ids best(Ids ids, const string &metric, int actor) {
        if (ids.empty())
            return {};
        if (metric == "nearest" && actor < 0)
            return fail("nearest 只能用于目标");
        auto value = [&](int id) -> double {
            auto &f = s.units[id];
            if (metric == "nearest")
                return (s.units[actor].pos - f.pos).sq();
            if (metric == "highest_hp")
                return -f.hp;
            if (metric == "lowest_pct")
                return double(f.hp) / f.maxHp;
            return f.hp;
        };
        return {*std::min_element(ids.begin(), ids.end(), [&](int a, int b) { return value(a) < value(b); })};
    }
    Ids resolve(string text, int side = 0, int actor = None) {
        if (text.starts_with('(') && text.ends_with(')'))
            text = trim(text.substr(1, text.size() - 2));
        if (text.starts_with("select "))
            return query(s, selected, text, issue);
        if (text == "self" && actor >= 0)
            return {actor};
        auto parts = split(text, '.');
        string prefix = parts.front();
        if (prefix == "enemy" || prefix == "enemies" || prefix == "ally" || prefix == "allies") {
            side = prefix.starts_with("ene");
            parts.erase(parts.begin());
        }
        Ids ids;
        for (auto &f : s.units)
            if (f.side == side && f.hp > 0 && (!side || !f.hidden()))
                ids.push_back(f.id);
        for (auto &part : parts) {
            if (part.empty())
                return fail("选择器不能为空");
            if (part == "all")
                continue;
            if (part == "selected") {
                Ids next;
                for (int id : selected)
                    if (contains(ids, id) && !contains(next, id))
                        next.push_back(id);
                ids = next;
            } else if (part == "casting")
                std::erase_if(ids, [&](int id) { return s.units[id].preparing == None; });
            else if (part == "lowest_hp" || part == "highest_hp" || part == "lowest_pct" || part == "nearest")
                ids = best(ids, part, actor);
            else {
                int role = None;
                for (int r : Careers)
                    if (part == RoleKeys[r] || part == Roles[r])
                        role = r;
                if (role != None) {
                    std::erase_if(ids, [&](int id) { return s.units[id].role != role; });
                    continue;
                }
                Ids next;
                for (auto slot : split(part, ',')) {
                    if (slot.starts_with('#'))
                        slot.erase(0, 1);
                    int n = 0;
                    auto end = slot.data() + slot.size();
                    auto parsed = std::from_chars(slot.data(), end, n);
                    if (parsed.ec != std::errc() || parsed.ptr != end || n < 1 || n > s.size)
                        return fail("无效的职业、选择器或队内编号");
                    int id = side * s.size + n - 1;
                    if (contains(ids, id) && !contains(next, id))
                        next.push_back(id);
                }
                ids = next;
            }
        }
        return ids;
    }
    Ids filter(Ids ids, string part) {
        if (ids.empty())
            return {};
        if (part == "lowest_pct" || part == "lowest_hp" || part == "highest_hp")
            return best(ids, part, None);
        if (part.starts_with("where ") || part.starts_with("order by ") || part.starts_with("limit ")) {
            string keys;
            for (int id : ids) {
                if (!keys.empty())
                    keys += ",";
                keys += to_string(id + 1);
            }
            return query(s, selected, "select id from (select * from units where id in (" + keys + ")) " + part,
                         issue);
        }
        auto subset = resolve(part);
        std::erase_if(ids, [&](int id) { return !contains(subset, id); });
        return ids;
    }
    Vec location(string text, int actor) {
        if (text == "here")
            return cursor.limit();
        string normalized = text;
        std::replace(normalized.begin(), normalized.end(), ',', ' ');
        std::istringstream in(normalized);
        Vec p;
        string extra;
        if (in >> p.x) {
            if (!(in >> p.y) || in >> extra || !p.finite() || p.len() > Radius)
                issue = "坐标无效或超出战场";
            return p;
        }
        auto targets = resolve(text, 1, actor);
        if (targets.empty()) {
            issue = "请指定合法落点";
            return {};
        }
        return s.units[targets.front()].pos;
    }
    Order parse(const Fighter &f, string part, const Ids &group) {
        Order o{head(part)};
        string arg = tail(part);
        int side = None;
        if (o.action == "move" || o.action == "advance") {
            auto p = location(arg, f.id);
            o.pos = formation(s, group, p).at(f.id);
        } else if (o.action == "attack" || o.action == "follow")
            side = o.action == "attack";
        else if (o.action == "cast") {
            o.skill = ability(f, head(arg));
            arg = tail(arg);
            if (o.skill == None) {
                issue = tag(f.id) + " 未装备该技能";
                return {};
            }
            auto aim = spell(o.skill).aim;
            if (aim == Ground)
                o.pos = location(arg, f.id);
            else if (aim == Self) {
                if (!arg.empty() && arg != "self")
                    issue = "该技能仅作用于自身";
                o.pos = f.pos;
            } else
                side = aim == Enemy;
        } else if ((o.action != "stop" && o.action != "hold") || !arg.empty())
            issue = "无效动作或多余参数";
        if (side != None) {
            auto targets = resolve(arg, side, f.id);
            if (targets.empty() || s.units[targets[0]].side != side) {
                issue = "目标缺失或阵营无效";
                return {};
            }
            o.target = targets[0];
            o.pos = s.units[o.target].pos;
        }
        return o;
    }
    string describe(const Order &o) const {
        string result = o.action == "cast" ? spell(o.skill).name : o.action;
        if (o.target >= 0)
            result += " " + tag(o.target);
        else if (o.action == "move" || spell(o.skill).aim == Ground)
            result += " (" + to_string(int(o.pos.x)) + "," + to_string(int(o.pos.y)) + ")";
        return result;
    }
};
} // namespace
Reply tacticsLine(Battle &game, string input, Ids selected, Vec cursor) {
    auto fail = [](string reason) { return Reply{std::move(reason), {}, {}, {}}; };
    auto &state = game.state();
    Parser p{state, std::move(selected), cursor, {}};
    if (std::count_if(input.begin(), input.end(), [](unsigned char c) { return (c & 192) != 128; }) > 768 ||
        input.find('\0') != string::npos || !cursor.finite())
        return fail("无效输入或命令过长");
    for (auto &c : input)
        if (c >= 'A' && c <= 'Z')
            c = char(c + 32);
        else if (c == '\t')
            c = ' ';
    for (auto [a, b] : {std::pair{"｜", "|"}, std::pair{"，", ","}}) {
        for (auto i = input.find(a); i != string::npos; i = input.find(a))
            input.replace(i, 3, b);
    }
    input = trim(input);
    Reply reply;
    if (input == "-p" || input == "-auto" || input == "-r") {
        if (input == "-p")
            game.pause(!state.paused);
        else if (input == "-auto")
            game.autoNext = !game.autoNext;
        else
            game.newRound();
        return reply;
    }
    if (input == "group" || input == "编队") {
        for (auto &f : state.units)
            if (!f.side) {
                reply.groups[one(f.role, {Warrior, Paladin}) ? 1 : 2].push_back(f.id);
                reply.groups[f.role == Warrior   ? 3
                             : f.role == Paladin ? 4
                             : f.role == Ranger  ? 5
                                                 : 6]
                    .push_back(f.id);
            }
        return reply;
    }
    if (input == "help" || input == "?" || input == "帮助" || input == "help sql") {
        reply.lines = {"all | attack enemy.nearest", "mage | cast frw here",
                       "select id from allies order by hp limit 1", "queue / clear / stop / group"};
        return reply;
    }
    bool append = input.starts_with('+');
    if (append)
        input = trim(input.substr(1));
    auto stages = split(input, '|');
    for (auto &part : stages)
        if (part.empty())
            return fail("指令段不能为空");
    size_t i = 0;
    Ids ids = action(stages[0]) ? p.resolve("selected") : p.resolve(stages[i++]);
    while (p.issue.empty() && i < stages.size() && !action(stages[i]))
        ids = p.filter(ids, stages[i++]);
    if (!p.issue.empty())
        return fail(p.issue);
    if (ids.empty())
        return fail("没有匹配的存活单位");
    bool own = std::all_of(ids.begin(), ids.end(), [&](int id) { return id < state.size; });
    if (own)
        reply.ids = ids;
    if (i == stages.size()) {
        for (int id : ids) {
            auto &f = state.units[id];
            reply.lines.push_back(p.tag(id) + Roles[f.role] + " " + to_string(f.hp) + "/" + to_string(f.maxHp));
        }
        return reply;
    }
    if (!own)
        return fail("只能向蓝队下达指令");
    if (i + 1 == stages.size() && stages[i] == "clear") {
        reply.error = game.clear(ids);
        return reply;
    }
    if (i + 1 == stages.size() && stages[i] == "queue") {
        for (int id : ids) {
            auto &f = state.units[id];
            string line = p.tag(id);
            if (!f.queued && f.preparing != None)
                line += " " + string(spell(f.preparing).name);
            if (!f.order.action.empty())
                line += " " + p.describe(f.order);
            for (auto &o : f.pending)
                line += " → " + p.describe(o);
            reply.lines.push_back(line);
        }
        return reply;
    }
    vector<Plan> plans;
    for (int id : ids) {
        Plan plan{id, {}};
        for (size_t j = i; j < stages.size(); ++j) {
            plan.orders.push_back(p.parse(state.units[id], stages[j], ids));
            if (!p.issue.empty())
                return fail(p.issue);
        }
        plans.push_back(std::move(plan));
    }
    auto problem = game.submit(plans, append);
    if (!problem.empty())
        return fail(problem);
    reply.lines.push_back(append ? "已追加" : state.paused ? "待执行" : "执行中");
    return reply;
}
} // namespace nvn
