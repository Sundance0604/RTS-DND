#pragma once
#include "NvnRules.h"
#include <filesystem>
namespace nvn {
struct LoadResult {
    Teams teams;
    string error;
    bool firstRun = false;
};
LoadResult loadRoster(const std::filesystem::path &file);
string saveRoster(const std::filesystem::path &file, const Teams &teams);
} // namespace nvn
