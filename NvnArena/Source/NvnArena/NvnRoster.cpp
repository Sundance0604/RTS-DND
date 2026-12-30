#include "NvnRoster.h"
#include <fstream>
#include <iomanip>
#include <sstream>
namespace nvn {
namespace fs = std::filesystem;
static string encode(const Teams &teams) {
    std::ostringstream stream;
    stream << "NVN-UE " << Version << " " << teams[0].size() << "\n";
    for (auto &side : teams)
        for (auto &c : side) {
            stream << c.face << " " << c.role << " " << c.branch << " " << c.level << " " << c.race << " "
                   << c.prey << " " << c.agent;
            for (auto x : c.scores)
                stream << " " << x;
            for (auto x : c.feats)
                stream << " " << x;
            for (auto x : c.book)
                stream << " " << x;
            stream << " " << c.equipment.size();
            for (auto &[slot, value] : c.equipment)
                stream << " " << slot << " " << std::quoted(value);
            stream << "\n";
        }
    return stream.str();
}
LoadResult loadRoster(const fs::path &file) {
    std::error_code ec;
    if (!fs::exists(file, ec) && !ec)
        return {defaults(), {}, true};
    LoadResult bad{{}, "UE 阵容损坏、版本不符或读取失败，已保留原文件"};
    if (ec || fs::file_size(file, ec) > 65536 || ec)
        return bad;
    std::ifstream stream(file, std::ios::binary);
    if (!stream)
        return bad;
    string bytes((std::istreambuf_iterator<char>(stream)), {});
    std::istringstream in(bytes);
    string magic;
    int version = 0, n = 0;
    if (!(in >> magic >> version >> n) || magic != "NVN-UE" || version != Version || n < 1 || n > 8)
        return bad;
    Teams result;
    for (auto &side : result)
        for (int i = 0; i < n; ++i) {
            Card c;
            in >> c.face >> c.role >> c.branch >> c.level >> c.race >> c.prey >> c.agent;
            for (auto &x : c.scores)
                in >> x;
            for (auto &x : c.feats)
                in >> x;
            for (auto &x : c.book)
                in >> x;
            int slots = 0;
            if (!(in >> slots) || slots < 0 || slots > 4)
                return bad;
            for (int j = 0; j < slots; ++j) {
                string slot, value;
                if (!(in >> slot >> std::quoted(value)) || !c.equipment.emplace(slot, value).second)
                    return bad;
            }
            if (!valid(c))
                return bad;
            side.push_back(c);
        }
    if (encode(result) != bytes)
        return bad;
    return {result, {}, false};
}
string saveRoster(const fs::path &file, const Teams &teams) {
    if (!valid(teams))
        return "无效阵容";
    auto existing = loadRoster(file);
    if (!existing.error.empty())
        return existing.error;
    std::error_code ec;
    if (file.has_parent_path())
        fs::create_directories(file.parent_path(), ec);
    if (ec)
        return "无法建立存档目录";
    auto tmp = file;
    tmp += ".writing";
    if (fs::exists(tmp, ec) || ec)
        return "存档临时文件已存在或不可读";
    std::ofstream out(tmp, std::ios::binary);
    if (!out)
        return "无法建立临时存档";
    out << encode(teams);
    out.close();
    if (!out || loadRoster(tmp).teams != teams)
        return "临时存档校验失败";
    fs::rename(tmp, file, ec);
    return ec ? "保存失败，原档保留" : "";
}
} // namespace nvn
