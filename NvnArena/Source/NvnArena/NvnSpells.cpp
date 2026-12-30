#include "NvnBattle.h"
namespace nvn {
static bool affected(const Fighter &f, const Fighter &b) {
    return b.hp > 0 && (b.side != f.side || (f.role == Mage && f.branch != Master && b.id != f.id));
}
static void timed(const Fighter &f, Fighter &b, int k, double duration) {
    b.timers[k] = duration;
    b.owners[k] = f.id;
}
bool Battle::maintaining(const Fighter &f) const {
    if (f.focus == None)
        return false;
    for (auto &z : zones)
        if (z.source == f.id && z.kind == f.focus)
            return true;
    for (auto &b : units)
        if (b.has(f.focus) && b.owners.contains(f.focus) && b.owners.at(f.focus) == f.id)
            return true;
    return false;
}
void Battle::stopFocus(Fighter &f) {
    int k = f.focus;
    if (k == None)
        return;
    f.focus = None;
    for (auto &b : units)
        if (b.owners.contains(k) && b.owners.at(k) == f.id) {
            b.owners.erase(k);
            if (k == Quicken && b.has(k))
                b.slow = std::max(1., b.slow);
            b.timers.erase(k);
        }
    std::erase_if(zones, [&](const Zone &z) { return z.source == f.id && z.kind == k; });
}
void Battle::mutate(Fighter &f, int amount) {
    int stat = f.card.agent, next = f.card.scores[stat] + amount,
        delta = modifier(next) - modifier(f.scores[stat]);
    f.scores[stat] = next;
    if (stat == Str) {
        f.mainMod += delta;
        f.bonus += delta;
        f.training = std::min(f.training, std::max(0, f.mainMod));
    } else if (stat == Con) {
        f.con += delta;
        f.saves[Fort] += delta;
        f.maxHp += 8 * delta;
        f.hp = std::max(1, f.hp + 8 * delta);
    } else {
        f.baseAc += delta;
        f.saves[Reflex] += delta;
    }
}
void Battle::burst(Fighter &f, int k, Vec p) {
    if (k == Thunder)
        p = f.pos;
    auto inside = [&](Vec pos) {
        if (k == Burn)
            return f.pos.dist(pos) <= spell(k).range && (pos - f.pos).norm().dot(f.facing) >= .7;
        return p.dist(pos) <= spell(k).area;
    };
    if (one(k, {Fireball, Burn, Mine}))
        std::erase_if(zones, [&](const Zone &z) {
            return z.kind == Web &&
                   (inside(z.pos) || (k != Burn && p.dist(z.pos) <= spell(k).area + spell(Web).area));
        });
    string kind = k == Dance      ? "fan"
                  : k == Burn     ? "flame"
                  : k == Mine     ? "mine_blast"
                  : k == Fireball ? "blast"
                  : k == Thunder  ? "wave"
                                  : "illusion";
    string detail = to_string(spell(k).area);
    if (k == Dance)
        detail = spell(k).name;
    if (k == Burn)
        detail = to_string(std::atan2(f.facing.y, f.facing.x));
    emit(kind, f.id, k, None, {}, k == Burn ? f.pos : p, detail);
    Ids targets;
    for (auto &b : units)
        if (affected(f, b) && inside(b.pos))
            targets.push_back(b.id);
    if (k == Sleep) {
        std::stable_sort(targets.begin(), targets.end(),
                         [&](int a, int b) { return units[a].hp < units[b].hp; });
        int pool = dice(5, 8);
        for (int id : targets) {
            auto &b = units[id];
            if (b.hp > pool)
                break;
            pool -= b.hp;
            b.cancel();
            b.preparing = None;
            timed(f, b, k, 2);
            record(f, b, k, "睡眠 2 秒");
        }
        return;
    }
    for (int id : targets) {
        auto &b = units[id];
        if (k == Decoy) {
            string check;
            if (!save(f, b, k, check)) {
                b.lure = p;
                b.cancel();
                b.preparing = None;
                timed(f, b, k, 2);
            }
            record(f, b, k, check);
        } else
            resolve(f, b, k);
    }
}
void Battle::execute(Fighter &f, int k, int t, Vec p, bool started) {
    if (!targetOK(f, k, t)) {
        f.preparing = None;
        f.reset();
        return;
    }
    auto &s = spell(k);
    bool unit = s.aim == Enemy || s.aim == Friend;
    if (unit)
        p = units[t].pos;
    int reach = s.range + 35 * (k == DivineSmite && f.has(Enlarge));
    if ((unit || (s.aim == Ground && !one(k, {Mist, Dance}))) && f.pos.dist(p) > reach) {
        f.preparing = None;
        f.order = {"cast", p, t, k};
        walk(f, p, t);
        return;
    }
    if (!started) {
        f.order = {};
        if (s.windup > 0) {
            f.cancel();
            f.begin();
            f.preparing = k;
            f.remaining = s.windup;
            f.aimId = t;
            f.aim = p;
            if (f.pos.dist(p) > 1)
                f.facing = (p - f.pos).norm();
            if (f.role != Mage || contains(f.usedSpells, k))
                return;
            f.remaining = 0;
        }
    }
    f.preparing = None;
    release(f, k, t, p);
}
void Battle::release(Fighter &f, int k, int t, Vec p) {
    if (!f.available(k) || !targetOK(f, k, t))
        return;
    const auto &s = spell(k);
    bool follow = k == Hook && f.has(Hook);
    if (movement(k)) {
        if (f.has(Net))
            return;
        if (k != Hook || follow) {
            p = landing(f, p, s.range);
            if (p.dist(f.pos) < 1 && !one(k, {Charge, Hook}))
                return;
        }
    }
    if (!follow)
        f.cd[k] = s.cooldown;
    if (f.uses.contains(k))
        --f.uses[k];
    f.timers.erase(Invis);
    f.timers.erase(Veil);
    if (concentration(k)) {
        stopFocus(f);
        f.focus = k;
    }
    if (f.role == Mage && !contains(f.usedSpells, k))
        f.usedSpells.push_back(k);
    if (k == Burn && p.dist(f.pos) > 0)
        f.facing = (p - f.pos).norm();
    Vec aim = (s.aim == Enemy || s.aim == Friend) ? units[t].pos : p;
    if (k == Burn && !aim.dist(f.pos))
        aim = f.pos + f.facing * s.range;
    emit("skill_released", f.id, k, t, f.pos, aim);
    if (s.windup > 0) {
        f.recovery = Recovery;
        f.casting = k;
        f.pose = Recovery;
    } else if (f.victim == None) {
        f.begin();
        f.casting = k;
        f.pose = .38;
    }
    switch (k) {
    case PowerHit:
    case Haste:
        f.timers[k] = s.duration;
        cue("buff", f, s.name, k);
        record(f, f, k, "生效");
        break;
    case Wind:
    case LayHands: {
        auto &ally = k == Wind ? f : units[t];
        int amount = std::min(ally.maxHp - ally.hp, dice(2, 8) + (k == Wind ? f.con : f.mainMod) + 4);
        ally.hp += amount;
        cue("heal", ally, "+" + to_string(amount), k, amount);
        record(f, ally, k, "+" + to_string(amount));
        break;
    }
    case Cleave:
        cue("cleave", f, "", k);
        for (auto &b : units)
            if (b.side != f.side && b.hp > 0 && f.pos.dist(b.pos) <= s.area)
                resolve(f, b, k);
        break;
    case Grease:
    case Web:
    case Sleet:
    case Mine:
    case Dark: {
        if (k == Mine) {
            auto mine = [&](const Zone &z) { return z.source == f.id && z.kind == Mine; };
            if (std::count_if(zones.begin(), zones.end(), mine) >= std::max(1, modifier(f.scores[Wis])))
                zones.erase(std::find_if(zones.begin(), zones.end(), mine));
        }
        zones.push_back({k, f.id, p, elapsed + s.duration, {}, ++zoneSeq});
        record(f, f, k, "持续 " + to_string(int(s.duration)) + " 秒");
        break;
    }
    case Charge:
    case Hook:
        if (k == Hook && !follow) {
            resolve(f, units[t], k);
            f.pos = landing(f, f.pos + (f.pos - p).norm() * 140, 140);
        } else {
            f.pos = p;
            if (k == Charge)
                timed(f, f, k, s.duration);
            else
                f.timers.erase(Hook);
            record(f, units[t], k, "突进");
        }
        cue("blink", f, "", k);
        break;
    case Mutagen:
    case Overload: {
        if (k == Mutagen) {
            timed(f, f, k, s.duration);
            mutate(f, 3);
        } else {
            timed(f, f, k, f.timers.at(Mutagen));
            f.overloadTick = 1;
            mutate(f, 6);
        }
        constexpr const char *names[] = {"力量", "敏捷", "体质"};
        record(f, f, k, names[f.card.agent] + to_string(f.scores[f.card.agent]));
        cue("buff", f, s.name, k);
        break;
    }
    case Shield:
    case Armor:
    case Invis:
    case Veil:
    case Mirror:
    case Quicken:
    case FalseLife:
    case Enlarge: {
        auto &ally = s.aim == Friend ? units[t] : f;
        if (k == FalseLife)
            ally.buffer = std::max(ally.buffer, dice(1, 4) + 6);
        else
            timed(f, ally, k, s.duration);
        if (k == Mirror)
            ally.images = 3;
        cue("buff", ally, s.name, k);
        record(f, ally, k, "生效");
        break;
    }
    case Fireball:
    case Burn:
    case Thunder:
    case Sleep:
    case Decoy:
        burst(f, k, p);
        break;
    case Phantasm:
    case Frost:
        resolve(f, units[t], k);
        break;
    case Counter:
        units[t].preparing = None;
        record(f, units[t], k, "打断");
        break;
    case Dispel: {
        auto &b = units[t];
        stopFocus(b);
        for (int effect : {Enlarge, Quicken, Shield, Armor, Mirror, Invis, Veil})
            b.timers.erase(effect);
        b.buffer = 0;
        record(f, b, k, "驱散");
        break;
    }
    case Magic:
    case Dart:
    case Net:
        for (int i = 0; i < (k == Magic ? 1 + (f.level - 1) / 2 : 1); ++i)
            launch(f, t, k, i * .1);
        break;
    case SmiteEvil:
        f.marked = t;
        cue("oath", units[t], s.name, k);
        record(f, units[t], k, "命中 +" + to_string(f.mainMod) + "  伤害 +4");
        break;
    case DivineSmite:
        cue("divine", units[t], s.name, k);
        resolve(f, units[t], k);
        break;
    case Mist:
    case Dance:
        if (k == Dance)
            burst(f, k, p);
        cue("blink", f, "", k);
        f.pos = p;
        cue("blink", f, "", k);
        record(f, f, k, "位移");
        break;
    }
}
void Battle::status(Fighter &f) {
    f.chaseTime = std::max(0., f.chaseTime - Dt);
    if (f.has(Overload) && (f.overloadTick -= Dt) <= Eps) {
        f.overloadTick += 1;
        wound(f, 3, "过载", Overload);
        record(f, f, Overload, "生命 −3");
        if (!f.hp)
            return;
    }
    for (auto it = f.timers.begin(); it != f.timers.end();) {
        if ((it->second -= Dt) > Eps) {
            ++it;
            continue;
        }
        if (it->first == Mutagen)
            mutate(f, 0);
        if (it->first == Quicken)
            f.slow = std::max(f.slow, 1.);
        it = f.timers.erase(it);
    }
    f.oily = f.sleet = false;
    // Explosions can remove webs or a dead caster's zones. Iterate stable identities.
    for (size_t i = 0; i < zones.size();) {
        auto &z = zones[i++];
        auto &source = units[z.source];
        int k = z.kind;
        if (k == Dark || !affected(source, f))
            continue;
        double distance = f.pos.dist(z.pos);
        if (distance > spell(k).area) {
            z.inside.erase(f.id);
            continue;
        }
        if (k == Mine) {
            if (distance <= 90) {
                auto pos = z.pos;
                auto serial = z.serial;
                zones.erase(zones.begin() + --i);
                burst(source, Mine, pos);
                if (!f.hp)
                    return;
                i = 0;
                while (i < zones.size() && zones[i].serial < serial)
                    ++i;
            }
            continue;
        }
        if (!z.inside.contains(f.id)) {
            string check;
            z.inside[f.id] = !save(source, f, k, check);
            record(source, f, k, check);
        }
        if (!z.inside.at(f.id))
            continue;
        if (k == Web)
            timed(source, f, k, Dt * 1.1);
        else {
            f.oily = true;
            if (k == Sleet)
                f.sleet = true;
        }
    }
    if (f.poisonLeft > 0 && (f.poisonNext -= Dt) <= Eps) {
        ++f.poisonNext;
        --f.poisonLeft;
        deal(units[f.poisonSource], f, Dart, {{Poison, dice(1, 4)}}, "毒伤");
    }
}
} // namespace nvn
