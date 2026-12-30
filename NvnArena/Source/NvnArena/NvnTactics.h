#pragma once
#include "NvnBattle.h"
namespace nvn {
struct Reply {
    string error;
    Ids ids;
    vector<string> lines;
    map<int, Ids> groups;
    bool ok() const { return error.empty(); }
};
Reply tacticsLine(Battle &game, string input, Ids selected = {}, Vec cursor = {});
Ids query(const Snapshot &state, const Ids &selected, string sql, string &issue);
inline constexpr const char *RoleKeys[] = {"warrior", "mage", "", "", "paladin", "ranger"};
} // namespace nvn
