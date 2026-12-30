#pragma once
#include "NvnRules.h"
namespace nvn {
struct Plan {
    int actor;
    vector<Order> orders;
};
class Battle : private Snapshot {
  public:
    Battle();
    bool configure(const Config &config);
    void newRound();
    void pause(bool value) { paused = value; }
    bool autoBlue = false, autoNext = true;
    void tick();
    void advance(double seconds);
    const Snapshot &state() const { return *this; }
    vector<Event> drain() {
        vector<Event> out;
        out.swap(events);
        return out;
    }
    string submit(const Command &cmd);
    string submit(const vector<Plan> &plans, bool append = false);
    string clear(const Ids &ids);
    const vector<Command> &commands() const { return submitted; }
    void replayDice(Ids inputs) {
        fixed = std::move(inputs);
        fixedIndex = 0;
    }
    size_t diceUsed() const { return fixedIndex; }
    bool replayError() const { return badDice; }

  private:
    friend struct TestAccess;
    Teams teams;
    uint64_t randomState = 0, eventSeq = 0, commandSeq = 0, zoneSeq = 0;
    double carry = 0, nextAI = 0, restart = 0;
    Ids fixed;
    size_t fixedIndex = 0;
    bool badDice = false;
    vector<Event> events;
    vector<Command> submitted;
    uint32_t random32();
    int dice(int count, int sides);
    void emit(string kind, int actor = None, int skill = None, int target = None,
              std::optional<Vec> origin = {}, std::optional<Vec> point = {}, string detail = {},
              std::optional<int> amount = {});
    void cue(string kind, const Fighter &f, string detail = "", int k = None, std::optional<int> amount = {});
    void record(const Fighter &f, const Fighter &b, int k, string detail);
    bool alive(int id) const;
    bool enemy(const Fighter &f, int id) const;
    int nearest(const Fighter &f) const;
    bool targetOK(const Fighter &f, int k, int t) const;
    string error(const Fighter &f, const Order &o) const;
    void dispatch(Fighter &f, Order o, bool continuing = false);
    void progress(Fighter &f);
    void apply(Fighter &f);
    void act(Fighter &f);
    void attack(Fighter &f);
    void walk(Fighter &f, Vec goal, int ignore = None);
    void separate();
    bool freeAt(const Fighter &f, Vec p) const;
    Vec landing(const Fighter &f, Vec goal, double range) const;
    void tactics(int side);
    void wound(Fighter &b, int amount, string label, int k);
    bool save(const Fighter &f, const Fighter &b, int k, string &check);
    void deal(Fighter &f, Fighter &b, int k, const vector<Part> &parts, string check, bool crit = false,
              bool half = false);
    void resolve(Fighter &f, Fighter &b, int k, const Shot *shot = nullptr);
    void execute(Fighter &f, int k, int t, Vec point, bool started);
    void release(Fighter &f, int k, int t, Vec point);
    void launch(const Fighter &f, int t, int k, double delay = 0);
    void projectiles();
    void burst(Fighter &f, int k, Vec point);
    void status(Fighter &f);
    void mutate(Fighter &f, int amount);
    bool maintaining(const Fighter &f) const;
    void stopFocus(Fighter &f);
};
map<int, Vec> formation(const Snapshot &state, Ids ids, Vec point);
} // namespace nvn
