using System.Runtime.InteropServices;
using System.Text;
using Godot;
using Result = Godot.Collections.Dictionary;

/// A private, single-query snapshot of living units. No game state is stored in SQLite.
public partial class UnitQuery : RefCounted
{
    private const string Lib = "winsqlite3.dll";
    private const int Row = 100, Done = 101, Deny = 1;
    private const int Read = 20, Select = 21, Function = 31;
    private const int Fields = 12;
    private static readonly string[] Roles = { "warrior", "mage", "rogue", "water", "paladin", "ranger" };

    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    private delegate int Filter(IntPtr ctx, int action, IntPtr table, IntPtr column, IntPtr db, IntPtr source);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    private delegate int Progress(IntPtr ctx);

    [DllImport(Lib)] private static extern int sqlite3_open([MarshalAs(UnmanagedType.LPUTF8Str)] string path, out IntPtr db);
    [DllImport(Lib)] private static extern int sqlite3_close(IntPtr db);
    [DllImport(Lib)] private static extern IntPtr sqlite3_errmsg(IntPtr db);
    [DllImport(Lib)] private static extern int sqlite3_exec(IntPtr db, [MarshalAs(UnmanagedType.LPUTF8Str)] string sql, IntPtr callback, IntPtr ctx, IntPtr error);
    [DllImport(Lib)] private static extern int sqlite3_set_authorizer(IntPtr db, Filter filter, IntPtr ctx);
    [DllImport(Lib)] private static extern void sqlite3_progress_handler(IntPtr db, int steps, Progress progress, IntPtr ctx);
    [DllImport(Lib)] private static extern int sqlite3_limit(IntPtr db, int category, int value);
    [DllImport(Lib)] private static extern int sqlite3_prepare_v2(IntPtr db, [MarshalAs(UnmanagedType.LPUTF8Str)] string sql, int size, out IntPtr statement, IntPtr tail);
    [DllImport(Lib)] private static extern int sqlite3_finalize(IntPtr statement);
    [DllImport(Lib)] private static extern int sqlite3_step(IntPtr statement);
    [DllImport(Lib)] private static extern IntPtr sqlite3_column_name(IntPtr statement, int col);
    [DllImport(Lib)] private static extern int sqlite3_column_type(IntPtr statement, int col);
    [DllImport(Lib)] private static extern long sqlite3_column_int64(IntPtr statement, int col);

    private static string Text(IntPtr ptr) => Marshal.PtrToStringUTF8(ptr) ?? "";
    private static Result Error(string message) => new() { ["error"] = message };

    private static int Authorize(IntPtr ctx, int action, IntPtr table, IntPtr column, IntPtr db, IntPtr source)
    {
        if (action == Select) return 0;
        if (action == Read && Text(table) is "units" or "allies" or "enemies") return 0;
        if (action == Function && Text(column).ToLowerInvariant() is
            "min" or "max" or "count" or "avg" or "sum" or "abs" or "round" or "coalesce" or "lower" or "upper" or "like")
            return 0;
        return Deny;
    }

    public Result Run(string query, int[] rows)
    {
        if (!OperatingSystem.IsWindows()) return Error("SQL 需要 Windows 内置 SQLite。普通选择器仍可用。");
        query = query.Trim();
        if (query.EndsWith(';')) query = query[..^1];
        if (!query.StartsWith("select ", StringComparison.OrdinalIgnoreCase) || query.Length > 768 ||
            query.IndexOfAny(new[] { ';', '\0', '?', ':', '@', '$' }) != -1 || query.Contains("--") || query.Contains("/*"))
            return Error("请只输入一条 SELECT id FROM allies 或 enemies 查询");
        if (rows.Length % Fields != 0 || rows.Length > 16 * Fields) return Error("单位快照异常");

        // Only integer fields from the simulator and fixed enum names enter setup SQL.
        var setup = new StringBuilder("""
            PRAGMA temp_store=MEMORY;
            CREATE TABLE units(id INTEGER PRIMARY KEY, slot INT, side TEXT COLLATE NOCASE,
              role TEXT COLLATE NOCASE, hp INT, max_hp INT, hp_pct REAL, ac INT,
              x INT, y INT, casting INT, selected INT, controlled INT);
            CREATE VIEW allies AS SELECT * FROM units WHERE side='ally';
            CREATE VIEW enemies AS SELECT * FROM units WHERE side='enemy';
            """);
        for (int i = 0; i < rows.Length; i += Fields)
        {
            string side = rows[i+2] == 0 ? "ally" : "enemy";
            string role = Roles[rows[i+3]];
            setup.Append($"INSERT INTO units VALUES({rows[i]},{rows[i+1]},'{side}','{role}',");
            setup.Append($"{rows[i+4]},{rows[i+5]},100.0*{rows[i+4]}/{rows[i+5]}");
            for (int j = 6; j < Fields; j++) setup.Append(',').Append(rows[i+j]);
            setup.Append(");");
        }
        setup.Append("PRAGMA query_only=ON;");
        IntPtr db = IntPtr.Zero, stmt = IntPtr.Zero;
        int budget = 100;
        Progress progress = ctx => --budget <= 0 ? 1 : 0;
        Filter filter = Authorize;
        try
        {
            if (sqlite3_open(":memory:", out db) != 0) return Error("无法创建战场快照");
            if (sqlite3_exec(db, setup.ToString(), IntPtr.Zero, IntPtr.Zero, IntPtr.Zero) != 0)
                return Error(Text(sqlite3_errmsg(db)));
            if (sqlite3_set_authorizer(db, filter, IntPtr.Zero) != 0) return Error("无法启用只读查询");
            sqlite3_limit(db, 3, 32); // expression depth
            sqlite3_limit(db, 4, 4);  // compound SELECT terms
            sqlite3_progress_handler(db, 500, progress, IntPtr.Zero);
            if (sqlite3_prepare_v2(db, query, -1, out stmt, IntPtr.Zero) != 0 || stmt == IntPtr.Zero)
                return Error(Text(sqlite3_errmsg(db)));
            if (!Text(sqlite3_column_name(stmt, 0)).Equals("id", StringComparison.OrdinalIgnoreCase))
                return Error("查询首列必须是 id，可用 SELECT id 或 SELECT *");
            var ids = new List<int>();
            int rc;
            while ((rc = sqlite3_step(stmt)) == Row)
            {
                long id = sqlite3_column_int64(stmt, 0);
                if (sqlite3_column_type(stmt, 0) != 1 || id is < 1 or > 16) return Error("查询必须返回单位编号");
                if (!ids.Contains((int)id - 1)) ids.Add((int)id - 1);
            }
            if (rc != Done) return Error(budget <= 0 ? "查询过于复杂，请减少联表" : Text(sqlite3_errmsg(db)));
            return new Result { ["ids"] = ids.ToArray() };
        }
        catch (Exception ex) when (ex is DllNotFoundException or EntryPointNotFoundException or BadImageFormatException)
        {
            return Error("系统 SQLite 不可用。可用 warrior.lowest_hp 等普通选择器。");
        }
        finally
        {
            if (stmt != IntPtr.Zero) sqlite3_finalize(stmt);
            if (db != IntPtr.Zero) sqlite3_close(db);
            GC.KeepAlive(filter);
            GC.KeepAlive(progress);
        }
    }
}
