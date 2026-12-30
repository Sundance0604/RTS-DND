#include "NvnBattle.h"
namespace nvn {
static string signedValue(int n) {
    return (n >= 0 ? "+" : "") + to_string(n);
}
void Battle::wound(Fighter &b, int amount, string label, int k) {
    b.hp = std::max(0, b.hp - amount);
    b.flash = .17;
    cue("hit", b, label + " −" + to_string(amount), k, amount);
    if (!b.hp) {
        stopFocus(b);
        b.marked = None;
        for (auto &other : units)
            if (other.marked == b.id)
                other.marked = None;
        b.reset();
        b.pending.clear();
        b.preparing = None;
        b.timers.clear();
        b.velocity = {};
        b.poisonLeft = 0;
        cue("down", b);
    }
}
bool Battle::save(const Fighter &f, const Fighter &b, int k, string &check) {
    int kind = spell(k).save, difficulty = dc(k, f.level, f.mainMod), roll = dice(1, 20);
    bool disadvantage = f.branch == Shadow && one(k, {Phantasm, Decoy});
    if (disadvantage)
        roll = std::min(roll, dice(1, 20));
    int bonus = b.saves[kind];
    if (b.branch == Spy && spell(k).rank)
        bonus += modifier(b.scores[Wis]);
    bool saved = succeeds(roll, bonus, difficulty);
    constexpr const char *names[] = {"强韧", "反射", "意志"};
    check = string(names[kind]) + " " + to_string(roll) + signedValue(bonus) + (disadvantage ? " 劣势" : "") +
            " / DC" + to_string(difficulty) + (saved ? " 成功" : " 失败");
    return saved;
}
void Battle::deal(Fighter &f, Fighter &b, int k, const vector<Part> &parts, string check, bool crit,
                  bool half) {
    auto result = damage(parts, b.resists, crit, half);
    int absorbed = std::min(b.buffer, result.amount), amount = result.amount - absorbed;
    b.buffer -= absorbed;
    string mark = crit ? " 重击×2" : half ? " 半伤" : "";
    if (amount > 0) {
        b.timers.erase(Sleep);
        wound(b, amount, spell(k).name + mark, k);
    }
    if (absorbed)
        result.label += " 护盾−" + to_string(absorbed);
    record(f, b, k, check + mark + " " + result.label + " −" + to_string(amount));
}
void Battle::resolve(Fighter &f, Fighter &b, int k, const Shot *shot) {
    if (b.hp <= 0)
        return;
    bool boosted = k == None && f.has(PowerHit), smite = f.marked == b.id && one(k, {None, DivineSmite});
    bool weapon = one(k, {None, Cleave, DivineSmite, Hook});
    bool favored = f.branch == Slayer && b.card.race == f.card.prey && weapon;
    bool crit = false, hit = true;
    string check = "必中";
    if (one(k, {Dance, Mine, Phantasm, Fireball, Thunder, Burn})) {
        hit = !save(f, b, k, check);
        if (!hit && k == Phantasm) {
            record(f, b, k, check + " 抵抗幻术");
            return;
        }
    } else if (k == Magic) {
        if (b.has(Shield)) {
            record(f, b, k, "护盾术抵挡");
            return;
        }
    } else {
        int bonus = (shot ? shot->bonus : f.bonus) + 2 * favored + (smite ? f.mainMod : 0);
        if (f.sleet && (f.role == Mage || one(k, {Net, Dart, Hook})))
            bonus -= 4;
        if (boosted) {
            bonus += 3;
            f.timers.erase(PowerHit);
        }
        if (f.role == Warrior && k == None) {
            f.training = f.lastOpponent == b.id ? std::min(f.training + 1, std::max(0, f.mainMod)) : 0;
            f.lastOpponent = b.id;
            bonus += f.training;
        }
        int roll = dice(1, 20);
        hit = succeeds(roll, bonus, b.ac());
        crit = weapon && hit && roll >= f.crit;
        check = to_string(roll) + signedValue(bonus) + " / AC" + to_string(b.ac()) + (smite ? " 辟邪" : "");
        if (hit && b.has(Mirror) && b.images > 0 && dice(1, b.images + 1) > 1) {
            if (--b.images == 0)
                b.timers.erase(Mirror);
            record(f, b, k, check + " 镜影抵挡");
            return;
        }
        if (!hit && k != Cleave) {
            cue("miss", b, string(spell(boosted ? PowerHit : k).name) + " 未中", k);
            record(f, b, k, check + "  未中");
            return;
        }
    }
    if (one(k, {Magic, Frost, Cleave, Phantasm, DivineSmite}))
        emit("skill_contact", f.id, k, b.id, f.pos, b.pos);
    if (k == Net) {
        b.timers[k] = spell(k).duration;
        b.cancel();
        b.velocity = {};
        cue("control", b, spell(k).name, k);
        record(f, b, k, check + "  AC −2");
        return;
    }
    vector<Part> parts;
    if (weapon) {
        int base = dice(1, f.role == Mage ? 4 : f.role == Ranger ? 6 : 8) + f.mainMod + 2 * favored;
        int holy = (k == DivineSmite ? dice(2, 8) : 0) + 4 * smite;
        if (boosted)
            base += dice(1, 8);
        if (f.has(Enlarge))
            base += dice(1, 4);
        if (k == Cleave && f.pos.dist(b.pos) > 150)
            base += dice(1, 6);
        parts.push_back({f.role == Mage ? Blunt : f.role == Ranger ? Pierce : Slash, std::max(1, base)});
        if (holy)
            parts.push_back({Holy, holy});
        if (hit && f.has(Charge)) {
            parts.push_back({Fire, dice(1, 6)});
            f.timers.erase(Charge);
        }
        if (hit && k == None && f.branch == Light) {
            f.chase = b.id;
            f.chaseTime = 2;
        }
        if (k == Hook) {
            f.timers[k] = 3;
            f.hookTarget = b.id;
        }
    } else
        switch (k) {
        case Frost:
            parts = {{Cold, dice(f.level >= 5 ? 2 : 1, 6)}};
            b.slow = std::max(b.slow, 2.);
            break;
        case Magic:
            parts = {{Force, dice(1, 4) + 1}};
            break;
        case Dance:
            parts = {{Pierce, std::max(1, dice(3, 6) + f.mainMod)}};
            break;
        case Phantasm:
            parts = {{Mind, dice(4, 8)}};
            break;
        case Fireball:
        case Burn:
        case Mine:
            parts = {{Fire, dice(k == Fireball ? 5 : 3, 6)}};
            break;
        case Thunder:
            parts = {{Sonic, dice(2, 8)}};
            if (hit)
                b.pos = (b.pos + (b.pos - f.pos).norm() * 180).limit();
            break;
        case Dart: {
            parts = {{Poison, std::max(1, dice(1, 4) + f.mainMod)}};
            string detail;
            if (!save(f, b, k, detail)) {
                if (!b.poisonLeft)
                    b.poisonNext = 1;
                b.poisonLeft = 4;
                b.poisonSource = f.id;
            }
            check += "  " + detail;
            break;
        }
        default:
            return;
        }
    deal(f, b, boosted ? PowerHit : k, parts, check, crit, !hit);
}
void Battle::launch(const Fighter &f, int t, int k, double delay) {
    shots.push_back({f.id, t, k, f.pos,
                     one(k, {Net, Magic}) ? 900.
                     : k == Dart          ? 1000.
                                          : 840.,
                     delay, f.bonus});
}
void Battle::projectiles() {
    for (int i = int(shots.size()) - 1; i >= 0; --i) {
        auto &m = shots[i];
        auto &b = units[m.to];
        if (b.hp <= 0) {
            shots.erase(shots.begin() + i);
            continue;
        }
        if (m.delay > Eps) {
            m.delay -= Dt;
            continue;
        }
        Vec off = b.pos - m.pos;
        m.pos = off.len() <= Dt * m.speed ? b.pos : m.pos + off.norm() * (Dt * m.speed);
        if (m.pos.dist(b.pos) <= 18) {
            Shot shot = m;
            shots.erase(shots.begin() + i);
            emit("projectile_arrived", shot.from, shot.skill, b.id, {}, b.pos);
            resolve(units[shot.from], b, shot.skill, &shot);
        }
    }
}
} // namespace nvn
