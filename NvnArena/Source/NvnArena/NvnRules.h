#pragma once
#include "NvnTypes.h"
namespace nvn {
inline constexpr int Careers[] = {Warrior, Mage, Ranger, Paladin};
inline constexpr int Paths[][4] = {{Wind, PowerHit, Cleave, Haste},
                                   {Wind, Mutagen, Cleave, Overload},
                                   {LayHands, Charge, DivineSmite, SmiteEvil},
                                   {Dance, Net, Hook, Veil},
                                   {Dance, Dart, Hook, Mine},
                                   {Frost, Magic, Web, Sleet},
                                   {Frost, Magic, Invis, Phantasm}};
inline constexpr int Book[][4] = {{Shield, Grease, Sleep, FalseLife},
                                  {Armor, Burn, Thunder, Decoy},
                                  {Mist, Mirror, Enlarge, Dark},
                                  {Counter, Fireball, Quicken, Dispel}};
inline constexpr int BookLevel[] = {1, 3, 3, 5};
enum Aim { Self, Enemy, Friend, Ground };
struct Spell {
    const char *name = "";
    Aim aim = Self;
    int range = 0, cooldown = 0;
    double windup = 0;
    int uses = 0;
    double duration = 0;
    int area = 0, save = None, rank = 0;
};
const Spell &spell(int k);
inline bool movement(int k) {
    return one(k, {Dance, Mist, Charge, Hook});
}
inline bool concentration(int k) {
    return one(k, {Web, Sleet, Invis, Decoy, Enlarge, Dark, Quicken});
}
inline int modifier(int n) {
    return int(std::floor((n - 10) / 2.0));
}
inline bool succeeds(int roll, int add, int dc) {
    return roll == 20 || (roll != 1 && roll + add >= dc);
}
inline int dc(int k, int level, int mod) {
    return 10 + (spell(k).rank ? spell(k).rank : level / 2) + mod;
}
inline int direct(int role, int level) {
    return role == Mage ? 2 + (level >= 3) + (level >= 5) : 2 * (level >= 3) + 2 * (level >= 5);
}
Card member(int face);
Teams defaults(int size = 3);
bool valid(const Card &c);
bool valid(const Teams &t);
std::optional<Stats> derive(const Card &c);
struct Part {
    Damage type;
    int raw;
};
struct Result {
    int amount = 0, prevented = 0;
    string label;
};
Result damage(const vector<Part> &parts, const array<int, 12> &resist, bool critical, bool half);
} // namespace nvn
