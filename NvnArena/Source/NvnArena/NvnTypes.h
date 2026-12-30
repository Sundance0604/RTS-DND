#pragma once
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <map>
#include <optional>
#include <string>
#include <vector>

namespace nvn {
using std::array;
using std::map;
using std::string;
using std::to_string;
using std::vector;
using Ids = vector<int>;
inline constexpr int Version = 1, None = -1, Radius = 878, Spacing = 103, MaxPlan = 12;
inline constexpr double Dt = 1.0 / 60, Eps = 1e-5, Recovery = 0.19;
inline constexpr double Pi = 3.141592653589793;
template <class C, class T> bool contains(const C &c, const T &key) {
    return std::find(c.begin(), c.end(), key) != c.end();
}
inline bool one(int key, std::initializer_list<int> choices) {
    return contains(choices, key);
}
struct Vec {
    float x = 0, y = 0;
    Vec operator+(Vec b) const { return {x + b.x, y + b.y}; }
    Vec operator-(Vec b) const { return {x - b.x, y - b.y}; }
    Vec operator*(double k) const { return {x * float(k), y * float(k)}; }
    Vec operator/(double k) const { return {x / float(k), y / float(k)}; }
    float dot(Vec b) const { return x * b.x + y * b.y; }
    float cross(Vec b) const { return x * b.y - y * b.x; }
    float sq() const { return dot(*this); }
    float len() const { return std::sqrt(sq()); }
    float dist(Vec b) const { return (*this - b).len(); }
    Vec norm() const { return sq() > 0 ? *this / len() : Vec{}; }
    Vec limit(double r = Radius) const { return len() > r ? norm() * r : *this; }
    Vec rotate(double a) const {
        float c = std::cos(float(a)), s = std::sin(float(a));
        return {x * c - y * s, x * s + y * c};
    }
    bool finite() const { return std::isfinite(sq()); }
};
enum Role { Warrior = 0, Mage = 1, Paladin = 4, Ranger = 5 };
enum Branch { Heavy, Mutant, Light, Slayer, Spy, Master, Shadow };
enum Feat { Improved, Tough, Mobile, Fortitude, Evasion, Resolve, FireWard, ColdWard };
enum Ability { Str, Dex, Con, Intellect, Wis, Cha };
enum Save { Fort, Reflex, Will };
enum Damage { Slash, Pierce, Blunt, Fire, Cold, Lightning, Acid, Poison, Force, Sonic, Mind, Holy };
enum Skill {
    Cleave = 6,
    PowerHit,
    Wind,
    Haste,
    Grease = 11,
    Magic,
    Enlarge,
    Net = 15,
    Dart,
    LayHands = 18,
    DivineSmite,
    SmiteEvil,
    Charge,
    Mutagen,
    Overload,
    Dance,
    Hook,
    Veil,
    Mine,
    Frost,
    Web,
    Invis,
    Sleet,
    Phantasm,
    Shield,
    Sleep,
    FalseLife,
    Armor,
    Burn,
    Thunder,
    Decoy,
    Mist,
    Mirror,
    Dark,
    Counter,
    Fireball,
    Quicken,
    Dispel
};
using Scores = array<int, 6>;
struct Card {
    int face = 0, role = Warrior, branch = Heavy, level = 5;
    Scores scores{16, 14, 14, 10, 12, 8};
    array<int, 3> feats{Improved, Tough, Mobile};
    array<int, 4> book{1, 2, 0, 1};
    int race = 0, prey = 0, agent = Str;
    map<string, string> equipment;
    bool operator==(const Card &) const = default;
};
using Teams = array<vector<Card>, 2>;
struct Config {
    Teams teams;
    uint64_t seed = 42, match = 1;
    int version = Version;
    double stepSeconds = Dt;
};
struct Order {
    string action;
    Vec pos{};
    int target = None, skill = None;
};
struct Command {
    uint64_t match, step, sequence;
    int actor;
    Order order;
    bool append = false;
    int round = 1;
};
struct Event {
    uint64_t match, step, sequence;
    int round;
    string kind;
    int actor = None, skill = None, target = None;
    std::optional<Vec> origin, point;
    string detail;
    std::optional<int> amount;
};
struct Stats {
    int role = 0, level = 0, branch = None, hp = 0, maxHp = 0, baseAc = 0, bab = 0, bonus = 0, mainMod = 0,
        con = 0, crit = 20;
    Scores scores{};
    array<int, 3> saves{};
    array<int, 12> resists{};
    Ids skills, feats;
    map<int, int> uses;
};
struct Fighter : Stats {
    int id = 0, side = 0;
    Card card;
    Vec pos, facing, velocity, aim, lure;
    Order order;
    vector<Order> pending;
    map<int, double> timers, cd;
    map<int, int> owners;
    Ids usedSpells;
    int marked = None, lastOpponent = None, training = 0, hookTarget = None, chase = None, focus = None,
        images = 0, buffer = 0;
    int preparing = None, aimId = None, victim = None, attackIndex = -1, casting = None, poisonLeft = 0,
        poisonSource = None, motionId = 0;
    double moveTime = 0, remaining = 0, swing = 0, wind = 0, recovery = 0, pose = 0, motionAge = 0,
           deadTime = 0, stun = 0, slow = 0, flash = 0;
    double poisonNext = 0, overloadTick = 0, chaseTime = 0;
    bool queued = false, oily = false, sleet = false;
    bool has(int k) const { return timers.contains(k) || (k == Net && timers.contains(Web)); }
    bool hidden() const { return has(Invis) || has(Veil); }
    int ac() const { return baseAc - 2 * has(Net) + 5 * has(Shield) + 3 * has(Armor); }
    bool available(int k) const {
        return cd.contains(k) && (cd.at(k) <= 0 || (k == Hook && has(Hook))) &&
               (!uses.contains(k) || uses.at(k) > 0);
    }
    bool busy() const {
        return order.action == "move" || order.action == "attack" || order.action == "cast" ||
               preparing != None || !pending.empty();
    }
    void cancel() {
        if (victim != None || recovery > 0)
            pose = 0;
        victim = None;
        wind = recovery = 0;
    }
    void reset() {
        order = {};
        queued = false;
        cancel();
    }
    void begin() {
        ++motionId;
        motionAge = 0;
    }
};
struct Shot {
    int from, to, skill;
    Vec pos;
    double speed, delay;
    int bonus;
};
struct Zone {
    int kind, source;
    Vec pos;
    double end;
    map<int, bool> inside;
    uint64_t serial;
};
struct Snapshot {
    uint64_t match = 0, step = 0;
    int round = 0, winner = None, size = 0;
    array<int, 2> scores{};
    bool paused = true;
    double elapsed = 0;
    vector<Fighter> units;
    vector<Shot> shots;
    vector<Zone> zones;
    vector<string> history;
};
} // namespace nvn
