#include "NvnBattle.h"
namespace nvn {
map<int, Vec> formation(const Snapshot &state, Ids ids, Vec point) {
    map<int, Vec> result;
    std::sort(ids.begin(), ids.end());
    ids.erase(std::unique(ids.begin(), ids.end()), ids.end());
    for (int id : ids)
        if (id < 0 || id >= int(state.units.size()))
            return {};
    int count = int(ids.size());
    if (count < 2) {
        if (count)
            result[ids[0]] = point.limit();
        return result;
    }
    double radius = std::max(82., (Spacing + 9.) / (2 * std::sin(Pi / count)));
    for (int i = 0; i < count; ++i)
        result[ids[i]] = Vec{1, 0}.rotate(2 * Pi * i / count) * radius;
    for (int pass = 0; pass < count; ++pass) {
        bool changed = false;
        for (int i = 0; i < count; ++i)
            for (int j = i + 1; j < count; ++j) {
                int a = ids[i], b = ids[j];
                if ((state.units[a].pos - state.units[b].pos).dot(result[a] - result[b]) < -.01) {
                    std::swap(result[a], result[b]);
                    changed = true;
                }
            }
        if (!changed)
            break;
    }
    for (auto &pair : result)
        pair.second = point.limit(Radius - pair.second.len()) + pair.second;
    return result;
}
int Battle::nearest(const Fighter &f) const {
    int target = None;
    float best = INFINITY;
    for (auto &b : units)
        if (enemy(f, b.id)) {
            float d = (b.pos - f.pos).sq();
            if (d < best) {
                target = b.id;
                best = d;
            }
        }
    return target;
}
bool Battle::freeAt(const Fighter &f, Vec p) const {
    for (auto &b : units)
        if (f.id != b.id && b.hp > 0 && (p - b.pos).sq() < (Spacing + 1) * (Spacing + 1))
            return false;
    return true;
}
Vec Battle::landing(const Fighter &f, Vec goal, double range) const {
    Vec desired = (f.pos + (goal - f.pos).limit(range)).limit();
    if (freeAt(f, desired))
        return desired;
    Vec back = (f.pos - desired).norm();
    if (!back.sq())
        back = f.facing * -1;
    for (int r = 12; r <= 360; r += 12)
        for (int i = 0; i < 24; ++i) {
            auto p = desired + back.rotate(i * 2 * Pi / 24) * r;
            if (p.len() <= Radius && f.pos.dist(p) <= range && freeAt(f, p))
                return p;
        }
    return f.pos;
}
static bool turn(Fighter &f, Vec dir, double angle) {
    if (std::abs(dir.x) < Eps && std::abs(dir.y) < Eps)
        return true;
    double delta = std::atan2(f.facing.cross(dir), f.facing.dot(dir)), limit = 10 * Dt;
    f.facing = std::abs(delta) <= limit ? dir.norm() : f.facing.rotate(std::copysign(limit, delta)).norm();
    return std::abs(delta) < angle;
}
void Battle::walk(Fighter &f, Vec goal, int ignore) {
    if (f.has(Net) || f.has(Sleep))
        return;
    Vec dir = (goal - f.pos).norm();
    double reach = std::min(195., double(f.pos.dist(goal)));
    for (auto &b : units) {
        if (b.id == f.id || b.id == ignore || b.hp <= 0)
            continue;
        Vec off = b.pos - f.pos;
        double along = dir.dot(off), across = dir.cross(off);
        if (along <= 0 || along >= reach || std::abs(across) > 103)
            continue;
        dir = dir.rotate((across > 0 ? -1 : 1) *
                         std::clamp((Spacing + 1. - std::abs(across)) / std::max(along, 45.), 0., 1.15));
    }
    if (!turn(f, dir, Pi / 4))
        return;
    double speed = f.role == Warrior ? 340 : f.role == Mage ? 325 : f.role == Paladin ? 335 : 345;
    if (contains(f.feats, int(Mobile)))
        speed *= 1.08;
    if (f.has(Veil) || f.has(Quicken))
        speed *= 1.3;
    if (f.chaseTime > 0 && dir.dot((units[f.chase].pos - f.pos).norm()) > .7)
        speed *= 1.15;
    if (f.slow > 0 || f.oily || f.preparing == Cleave)
        speed *= .5;
    f.velocity = f.facing * std::min(speed, f.pos.dist(goal) / Dt);
    f.pos = (f.pos + f.velocity * Dt).limit();
}
void Battle::separate() {
    for (auto &a : units)
        if (a.hp > 0)
            for (int j = a.id + 1; j < int(units.size()); ++j) {
                auto &b = units[j];
                if (b.hp <= 0)
                    continue;
                Vec diff = b.pos - a.pos;
                float d = diff.len();
                if (d >= Spacing)
                    continue;
                Vec push = (d > .001 ? diff / d : Vec{0, -1}) * (Spacing - d);
                double share = .5;
                if (a.velocity.sq() > 0 && !b.velocity.sq())
                    share = .92;
                else if (b.velocity.sq() > 0 && !a.velocity.sq())
                    share = .08;
                a.pos = (a.pos - push * share).limit();
                b.pos = (b.pos + push * (1 - share)).limit();
            }
}
static double marker(const Fighter &f) {
    constexpr int frames[][3] = {{20, 24}, {18, 18}, {0}, {0}, {24, 24, 30}, {21, 20}};
    return frames[f.role][f.attackIndex] * Dt;
}
void Battle::attack(Fighter &f) {
    double reach = f.role == Mage ? 600
                                  : (f.role == Warrior   ? 131
                                     : f.role == Paladin ? 135
                                                         : 125) +
                                        35 * f.has(Enlarge);
    if (f.victim != None) {
        auto &b = units[f.victim];
        if (!enemy(f, b.id) || f.pos.dist(b.pos) > reach + 50) {
            f.cancel();
            return;
        }
        bool ready = turn(f, b.pos - f.pos, Pi / 8);
        f.wind = std::max(0., f.wind - Dt);
        f.pose = f.wind + Recovery;
        if (f.wind > Eps)
            return;
        f.wind = 0;
        if (!ready) {
            f.motionAge = marker(f) - Dt;
            return;
        }
        f.victim = None;
        f.recovery = Recovery;
        if (f.role == Mage)
            launch(f, b.id, None);
        else
            resolve(f, b, None);
        return;
    }
    if (f.recovery > 0) {
        f.recovery = std::max(0., f.recovery - Dt);
        if (f.recovery > 0)
            return;
    }
    auto &o = f.order;
    if (o.action == "attack" && !enemy(f, o.target))
        f.reset();
    int t = o.action == "attack" ? o.target : nearest(f);
    if (o.action.empty() && enemy(f, f.marked))
        t = f.marked;
    if (t < 0)
        return;
    Vec p = units[t].pos;
    double d = f.pos.dist(p);
    if (d > reach) {
        if (o.action == "advance" && d > 430 && f.pos.dist(o.pos) > 28)
            walk(f, o.pos);
        else if (o.action != "hold")
            walk(f, p, t);
        return;
    }
    if (!turn(f, p - f.pos, Pi / 8) || f.swing > 0)
        return;
    f.timers.erase(Veil);
    f.timers.erase(Invis);
    f.swing = 1.6;
    f.victim = t;
    f.attackIndex = (f.attackIndex + 1) % (f.role == Paladin ? 3 : 2);
    f.begin();
    f.wind = marker(f);
    f.casting = None;
    f.pose = f.wind + Recovery;
}
void Battle::tactics(int side) {
    for (auto &f : units) {
        if (f.side != side || f.hp <= 0 || f.has(Sleep) || f.preparing != None || f.order.action == "cast")
            continue;
        int t = enemy(f, f.marked) ? f.marked : nearest(f);
        if (t < 0)
            continue;
        double d = f.pos.dist(units[t].pos);
        for (int k : f.skills) {
            if (!f.available(k) || (concentration(k) && maintaining(f)) || (k == Charge && d <= 140) ||
                (k == Mist && d < 290))
                continue;
            const auto &s = spell(k);
            Order o{"cast", f.pos, None, k};
            if (s.aim == Friend) {
                int best = -1;
                for (const auto &b : units) {
                    if (b.side != side || b.hp <= 0 || b.has(k) || b.pos.dist(f.pos) > s.range)
                        continue;
                    int priority = k == LayHands ? b.maxHp - b.hp : one(b.role, {Warrior, Paladin}) ? 2 : 1;
                    if (priority > best) {
                        best = priority;
                        o.target = b.id;
                        o.pos = b.pos;
                    }
                }
                if (best < 0 || (k == LayHands && best < 7))
                    continue;
            } else if (s.aim == Enemy) {
                if (d > s.range || units[t].has(k) || (k == SmiteEvil && f.marked == t))
                    continue;
                if (k == DivineSmite && f.marked != t && f.cd.contains(SmiteEvil) && f.cd.at(SmiteEvil) <= 0)
                    continue;
                o.target = t;
                o.pos = units[t].pos;
            } else if (s.aim == Ground) {
                if (d > s.range)
                    continue;
                o.pos = units[t].pos;
            } else if (k == Wind) {
                if (f.maxHp - f.hp < 12)
                    continue;
            } else if (one(k, {Shield, Veil, Overload, Mutagen, Mirror, FalseLife})) {
                if (d > 450)
                    continue;
            } else if (one(k, {PowerHit, Haste})) {
                if (d > 235 || f.has(Net))
                    continue;
            } else if (d > s.range)
                continue;
            if (error(f, o).empty()) {
                dispatch(f, o);
                break;
            }
        }
    }
}
} // namespace nvn
