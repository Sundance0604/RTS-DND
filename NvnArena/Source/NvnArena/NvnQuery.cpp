#include "NvnTactics.h"
#include <memory>
#include <sstream>
#include <string_view>
#include <winsqlite/winsqlite3.h>
namespace nvn {
static int authorize(void *, int op, const char *table, const char *column, const char *, const char *) {
    using namespace std::literals;
    if (op == SQLITE_SELECT)
        return SQLITE_OK;
    if (op == SQLITE_READ && table && (table == "units"sv || table == "allies"sv || table == "enemies"sv))
        return SQLITE_OK;
    if (op == SQLITE_FUNCTION && column)
        for (auto name :
             {"min", "max", "count", "avg", "sum", "abs", "round", "coalesce", "lower", "upper", "like"})
            if (std::string_view(column) == name)
                return SQLITE_OK;
    return SQLITE_DENY;
}
Ids query(const Snapshot &state, const Ids &selected, string sql, string &issue) {
    auto fail = [&](string text) {
        issue = "SQL " + text;
        return Ids{};
    };
    if (sql.ends_with(';'))
        sql.pop_back();
    if (!sql.starts_with("select ") || sql.size() > 768 || sql.find_first_of(";?:@$") != string::npos ||
        sql.find('\0') != string::npos || sql.find("--") != string::npos || sql.find("/*") != string::npos)
        return fail("只允许单条 SELECT");
    sqlite3 *raw = nullptr;
    int rc = sqlite3_open(":memory:", &raw);
    std::unique_ptr<sqlite3, decltype(&sqlite3_close)> db(raw, sqlite3_close);
    if (rc != SQLITE_OK)
        return fail("无法创建快照");
    std::ostringstream setup;
    setup << "PRAGMA temp_store=MEMORY; CREATE TABLE units(id INTEGER PRIMARY KEY,slot INT,side TEXT COLLATE "
             "NOCASE,role TEXT COLLATE NOCASE,hp INT,max_hp INT,hp_pct REAL,ac INT,x INT,y INT,casting "
             "INT,selected INT,controlled INT);"
             "CREATE VIEW allies AS SELECT * FROM units WHERE side='ally';CREATE VIEW enemies AS SELECT * FROM "
             "units WHERE side='enemy';";
    Ids visible;
    for (auto &f : state.units) {
        if (f.hp <= 0 || (f.side && f.hidden()))
            continue;
        visible.push_back(f.id);
        setup << "INSERT INTO units VALUES(" << f.id + 1 << "," << f.id % state.size + 1 << ",'"
              << (f.side ? "enemy" : "ally") << "','" << RoleKeys[f.role] << "'," << f.hp << "," << f.maxHp
              << ",100.0*" << f.hp << "/" << f.maxHp << "," << f.ac() << "," << std::lround(f.pos.x) << ","
              << std::lround(f.pos.y) << "," << (f.preparing != None) << "," << contains(selected, f.id) << ","
              << (f.has(Net) || f.has(Sleep)) << ");";
    }
    setup << "PRAGMA query_only=ON;";
    if (sqlite3_exec(raw, setup.str().c_str(), nullptr, nullptr, nullptr) != SQLITE_OK ||
        sqlite3_set_authorizer(raw, authorize, nullptr) != SQLITE_OK)
        return fail("无法启动只读查询");
    sqlite3_limit(raw, SQLITE_LIMIT_EXPR_DEPTH, 32);
    sqlite3_limit(raw, SQLITE_LIMIT_COMPOUND_SELECT, 4);
    int budget = 100;
    sqlite3_progress_handler(raw, 500, [](void *n) -> int { return --*static_cast<int *>(n) <= 0; }, &budget);
    sqlite3_stmt *stmt = nullptr;
    rc = sqlite3_prepare_v2(raw, sql.c_str(), -1, &stmt, nullptr);
    std::unique_ptr<sqlite3_stmt, decltype(&sqlite3_finalize)> handle(stmt, sqlite3_finalize);
    if (rc != SQLITE_OK || !stmt)
        return fail(sqlite3_errmsg(raw));
    if (string(sqlite3_column_name(stmt, 0)) != "id")
        return fail("首列必须是 id");
    Ids ids;
    while ((rc = sqlite3_step(stmt)) == SQLITE_ROW) {
        auto n = sqlite3_column_int64(stmt, 0);
        if (sqlite3_column_type(stmt, 0) != SQLITE_INTEGER || n < 1 || n > 16 || !contains(visible, int(n) - 1))
            return fail("无效编号");
        if (!contains(ids, int(n) - 1))
            ids.push_back(int(n) - 1);
    }
    if (rc != SQLITE_DONE)
        return fail(budget <= 0 ? "查询过于复杂" : sqlite3_errmsg(raw));
    return ids;
}
} // namespace nvn
