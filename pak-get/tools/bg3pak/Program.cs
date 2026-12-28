using System.Diagnostics;
using System.Globalization;
using System.Reflection;
using System.Text;
using LSLib.LS;
using LSLib.LS.Enums;
using LSLib.VirtualTextures;

// Small read-only helper around LSLib: list, validate and extract files from BG3 .pak archives.
namespace Bg3Pak;

internal static class Program
{
    private sealed record PlanRow(string Category, string Pak, string Path, string DetailSource, string DetailId);

    private sealed record ExtractRow(
        string Category,
        string Pak,
        string Path,
        string Status,
        long ExpectedSize,
        long ActualSize,
        string Command,
        string Message);

    private static int Main(string[] args)
    {
        if (args.Length == 0)
        {
            Console.Error.WriteLine("usage: bg3pak <list|inspect|extract|validate|extract-plan|types> ...");
            return 2;
        }

        try
        {
            switch (args[0])
            {
                case "list":
                    return ListPak(args[1], args.Length > 2 ? args[2] : null);
                case "inspect":
                    return Inspect(args[1], args[2]);
                case "extract":
                    return ExtractOne(args[1], args[2], args[3]);
                case "validate":
                    return ValidatePlan(args[1], args[2]);
                case "extract-plan":
                    return ExtractPlan(args[1], args[2], args[3]);
                case "types":
                    return DumpTypes(args.Length > 1 ? args[1] : null);
                case "lsf-refs":
                    return LsfRefs(args[1]);
                case "banks":
                    return FindBanks(args[1], args.Length > 2 ? args[2] : null);
                case "material-params":
                    return DumpMaterialParameters(args[1]);
                case "find-bank-id":
                    return FindBankId(args[1], args[2], args.Length > 3 ? args[3] : null);
                case "gts":
                    return FindGtsEntries(args[1], args.Length > 2 ? args[2] : null);
                case "gr2info":
                    return Gr2Info(args[1]);
                case "meshbin":
                    return Gr2ToMeshBin(args[1], args[2]);
                default:
                    Console.Error.WriteLine("unknown command: " + args[0]);
                    return 2;
            }
        }
        catch (Exception ex)
        {
            Console.Error.WriteLine(ex.ToString());
            return 1;
        }
    }

    private static Package Open(string pakPath)
    {
        var reader = new PackageReader();
        return reader.Read(pakPath, false);
    }

    private static string NormalizePath(string value) =>
        (value ?? string.Empty).Replace('\\', '/').Trim().TrimStart('/');

    private static string NormalizeForMatch(string value) => NormalizePath(value).ToLowerInvariant();

    private static string[] ParseCsvLine(string line)
    {
        var result = new List<string>();
        var current = new StringBuilder();
        var inQuotes = false;
        for (var i = 0; i < line.Length; i++)
        {
            var ch = line[i];
            if (inQuotes)
            {
                if (ch == '"')
                {
                    if (i + 1 < line.Length && line[i + 1] == '"')
                    {
                        current.Append('"');
                        i++;
                    }
                    else
                    {
                        inQuotes = false;
                    }
                }
                else
                {
                    current.Append(ch);
                }
            }
            else if (ch == '"')
            {
                inQuotes = true;
            }
            else if (ch == ',')
            {
                result.Add(current.ToString());
                current.Clear();
            }
            else
            {
                current.Append(ch);
            }
        }
        result.Add(current.ToString());
        return result.ToArray();
    }

    private static List<PlanRow> ReadPlan(string planPath)
    {
        var rows = new List<PlanRow>();
        using var reader = new StreamReader(planPath, Encoding.UTF8, true);
        var header = reader.ReadLine() ?? throw new InvalidDataException("Empty plan file");
        _ = ParseCsvLine(header);
        string? line;
        var lineNo = 1;
        while ((line = reader.ReadLine()) != null)
        {
            lineNo++;
            if (string.IsNullOrWhiteSpace(line)) continue;
            var fields = ParseCsvLine(line);
            if (fields.Length < 3)
            {
                Console.Error.WriteLine($"plan line {lineNo}: expected at least 3 fields, got {fields.Length}");
                continue;
            }
            rows.Add(new PlanRow(
                fields[0].Trim(),
                fields[1].Trim(),
                NormalizePath(fields[2]),
                fields.Length > 3 ? fields[3] : string.Empty,
                fields.Length > 4 ? fields[4] : string.Empty));
        }
        return rows;
    }

    private static Dictionary<string, PackagedFileInfo> BuildEntryIndex(Package pak)
    {
        var index = new Dictionary<string, PackagedFileInfo>(StringComparer.OrdinalIgnoreCase);
        foreach (var entry in pak.Files)
            index[NormalizePath(entry.Name)] = entry;
        return index;
    }

    private static string CategoryToDirectory(string category) =>
        NormalizePath(category).Replace('/', Path.DirectorySeparatorChar);

    private static string ResolveOutput(string outRoot, string category, string relativePath)
    {
        var root = Path.GetFullPath(outRoot);
        var candidate = Path.GetFullPath(Path.Combine(root, CategoryToDirectory(category), relativePath.Replace('/', Path.DirectorySeparatorChar)));
        var prefix = root.EndsWith(Path.DirectorySeparatorChar) ? root : root + Path.DirectorySeparatorChar;
        if (!candidate.StartsWith(prefix, StringComparison.OrdinalIgnoreCase))
            throw new InvalidOperationException("refusing output outside destination: " + candidate);
        return candidate;
    }

    private static int ListPak(string pakPath, string? outFile)
    {
        using var pak = Open(pakPath);
        var lines = new List<string>(pak.Files.Count);
        foreach (var f in pak.Files)
            lines.Add(f.Name);
        if (outFile != null)
            File.WriteAllLines(outFile, lines);
        else
            foreach (var line in lines)
                Console.WriteLine(line);
        Console.Error.WriteLine($"listed {lines.Count} entries from {Path.GetFileName(pakPath)}");
        return 0;
    }

    private static int Inspect(string pakPath, string name)
    {
        using var pak = Open(pakPath);
        var match = pak.Files.FirstOrDefault(f => string.Equals(f.Name, name, StringComparison.OrdinalIgnoreCase));
        if (match == null)
        {
            Console.Error.WriteLine("not found: " + name);
            return 1;
        }
        var props = match.GetType().GetProperties(BindingFlags.Public | BindingFlags.Instance);
        foreach (var p in props)
        {
            try { Console.WriteLine($"{p.Name} = {p.GetValue(match)}"); }
            catch (Exception ex) { Console.WriteLine($"{p.Name} = <error: {ex.Message}>"); }
        }
        var fields = match.GetType().GetFields(BindingFlags.Public | BindingFlags.Instance);
        foreach (var f in fields)
        {
            try { Console.WriteLine($"{f.Name} = {f.GetValue(match)}"); }
            catch (Exception ex) { Console.WriteLine($"{f.Name} = <error: {ex.Message}>"); }
        }
        try { Console.WriteLine($"Size() = {match.Size()}"); } catch (Exception ex) { Console.WriteLine("Size() error: " + ex.Message); }
        return 0;
    }

    private static int ExtractOne(string pakPath, string name, string destination)
    {
        using var pak = Open(pakPath);
        var match = pak.Files.FirstOrDefault(f => string.Equals(f.Name, name, StringComparison.OrdinalIgnoreCase));
        if (match == null)
        {
            Console.Error.WriteLine("not found: " + name);
            return 1;
        }
        Directory.CreateDirectory(Path.GetDirectoryName(Path.GetFullPath(destination))!);
        using (var input = match.CreateContentReader())
        using (var output = File.Create(destination))
            input.CopyTo(output);
        Console.WriteLine($"{name} -> {destination} ({new FileInfo(destination).Length} bytes)");
        return 0;
    }

    private static int ValidatePlan(string planPath, string reportPath)
    {
        var rows = ReadPlan(planPath);
        var report = new List<ExtractRow>();
        foreach (var group in rows.GroupBy(r => r.Pak, StringComparer.OrdinalIgnoreCase).OrderBy(g => g.Key))
        {
            Package? pak = null;
            Dictionary<string, PackagedFileInfo>? index = null;
            try
            {
                Console.WriteLine($"checking {Path.GetFileName(group.Key)} ({group.Count()} planned rows)");
                pak = Open(group.Key);
                index = BuildEntryIndex(pak);
            }
            catch (Exception ex)
            {
                Console.Error.WriteLine($"cannot open {group.Key}: {ex.Message}");
                foreach (var row in group)
                    report.Add(new ExtractRow(row.Category, row.Pak, row.Path, "pak-error", 0, 0, string.Empty, ex.Message));
                continue;
            }
            foreach (var row in group)
            {
                if (index!.TryGetValue(row.Path, out var entry))
                {
                    report.Add(new ExtractRow(row.Category, row.Pak, row.Path, "found", (long)entry.Size(), 0, string.Empty, string.Empty));
                }
                else
                {
                    report.Add(new ExtractRow(row.Category, row.Pak, row.Path, "missing", 0, 0, string.Empty, string.Empty));
                }
            }
            pak.Dispose();
        }

        WriteReport(reportPath, report);
        var missing = report.Count(r => r.Status != "found");
        Console.WriteLine($"planned={report.Count} found={report.Count(r => r.Status == "found")} missing_or_error={missing}");
        foreach (var group in report.Where(r => r.Status != "found").GroupBy(r => r.Category))
            Console.WriteLine($"  {group.Key}: {group.Count()}");
        foreach (var item in report.Where(r => r.Status != "found").Take(30))
            Console.WriteLine($"  MISSING {item.Status}: {Path.GetFileName(item.Pak)} :: {item.Path}");
        return missing == 0 ? 0 : 1;
    }

    private static int ExtractPlan(string planPath, string outRoot, string reportPath)
    {
        var rows = ReadPlan(planPath);
        var report = new List<ExtractRow>();
        var sw = Stopwatch.StartNew();
        long totalBytes = 0;
        var extracted = 0;
        var alreadyThere = 0;

        foreach (var group in rows.GroupBy(r => r.Pak, StringComparer.OrdinalIgnoreCase).OrderBy(g => g.Key))
        {
            Console.WriteLine($"opening {Path.GetFileName(group.Key)} ({group.Count()} rows)");
            Package? pak = null;
            Dictionary<string, PackagedFileInfo>? index = null;
            try
            {
                pak = Open(group.Key);
                index = BuildEntryIndex(pak);
            }
            catch (Exception ex)
            {
                Console.Error.WriteLine($"cannot open {group.Key}: {ex.Message}");
                foreach (var row in group)
                    report.Add(new ExtractRow(row.Category, row.Pak, row.Path, "pak-error", 0, 0, "failed", ex.Message));
                continue;
            }

            var processedInPak = 0;
            foreach (var row in group)
            {
                processedInPak++;
                if (!index!.TryGetValue(row.Path, out var entry))
                {
                    report.Add(new ExtractRow(row.Category, row.Pak, row.Path, "missing", 0, 0, "failed", "not in pak"));
                    continue;
                }
                var expected = (long)entry.Size();
                try
                {
                    var destination = ResolveOutput(outRoot, row.Category, row.Path);
                    if (File.Exists(destination) && new FileInfo(destination).Length == expected)
                    {
                        alreadyThere++;
                        report.Add(new ExtractRow(row.Category, row.Pak, row.Path, "exists", expected, expected, "skipped", string.Empty));
                        continue;
                    }
                    Directory.CreateDirectory(Path.GetDirectoryName(destination)!);
                    using (var input = entry.CreateContentReader())
                    using (var output = new FileStream(destination, FileMode.Create, FileAccess.Write, FileShare.None, 1 << 20))
                    {
                        input.CopyTo(output, 1 << 20);
                    }
                    var actual = new FileInfo(destination).Length;
                    if (actual != expected)
                        throw new IOException($"size mismatch: wrote {actual}, expected {expected}");
                    totalBytes += actual;
                    extracted++;
                    report.Add(new ExtractRow(row.Category, row.Pak, row.Path, "extracted", expected, actual, "ok", string.Empty));
                }
                catch (Exception ex)
                {
                    Console.Error.WriteLine($"FAILED {row.Category} :: {row.Path} :: {ex.Message}");
                    report.Add(new ExtractRow(row.Category, row.Pak, row.Path, "error", expected, 0, "failed", ex.Message));
                }

                if (processedInPak % 500 == 0)
                    Console.WriteLine($"  {Path.GetFileName(group.Key)}: {processedInPak}/{group.Count()} rows, extracted={extracted}, skipped={alreadyThere}, elapsed={sw.Elapsed:hh\\:mm\\:ss}");
            }
            pak.Dispose();
            Console.WriteLine($"done {Path.GetFileName(group.Key)}: rows={group.Count()}, elapsed={sw.Elapsed:hh\\:mm\\:ss}");
        }

        WriteReport(reportPath, report);
        var missing = report.Count(r => r.Status is "missing" or "pak-error");
        var errors = report.Count(r => r.Status == "error");
        Console.WriteLine($"SUMMARY rows={report.Count} extracted={extracted} already_there={alreadyThere} missing={missing} errors={errors} bytes={totalBytes} elapsed={sw.Elapsed:hh\\:mm\\:ss}");
        foreach (var group in report.GroupBy(r => r.Status))
            Console.WriteLine($"  status {group.Key}: {group.Count()}");
        foreach (var item in report.Where(r => r.Status is "missing" or "error" or "pak-error").Take(50))
            Console.WriteLine($"  FAILED {item.Status}: {item.Category} :: {Path.GetFileName(item.Pak)} :: {item.Path} :: {item.Message}");
        return missing + errors == 0 ? 0 : 1;
    }

    private static void WriteReport(string reportPath, List<ExtractRow> rows)
    {
        var dir = Path.GetDirectoryName(Path.GetFullPath(reportPath));
        if (!string.IsNullOrEmpty(dir)) Directory.CreateDirectory(dir);
        using var writer = new StreamWriter(reportPath, false, new UTF8Encoding(true));
        writer.WriteLine("category,pak,path,status,expected_size,actual_size,command,message");
        foreach (var r in rows)
        {
            writer.WriteLine(string.Join(",",
                Escape(r.Category), Escape(r.Pak), Escape(r.Path), Escape(r.Status),
                r.ExpectedSize.ToString(CultureInfo.InvariantCulture),
                r.ActualSize.ToString(CultureInfo.InvariantCulture),
                Escape(r.Command), Escape(r.Message)));
        }
    }

    private static string Escape(string? value)
    {
        value ??= string.Empty;
        if (value.Contains(',') || value.Contains('"') || value.Contains('\n') || value.Contains('\r'))
            return "\"" + value.Replace("\"", "\"\"") + "\"";
        return value;
    }

    private static int LsfRefs(string filePath)
    {
        var resource = ResourceUtils.LoadResource(filePath, ResourceFormat.LSF, new ResourceLoadParameters());
        foreach (var region in resource.Regions)
        {
            Console.WriteLine($"REGION {region.Key}");
            Walk(region.Value, region.Key, 0);
        }
        return 0;

        void Walk(Node node, string path, int depth)
        {
            foreach (var kv in node.Attributes)
            {
                var text = kv.Value?.Value?.ToString() ?? string.Empty;
                if (text.Length == 0) continue;
                var interesting =
                    kv.Key.Contains("Texture", StringComparison.OrdinalIgnoreCase) ||
                    kv.Key.Contains("Path", StringComparison.OrdinalIgnoreCase) ||
                    kv.Key.Contains("Resource", StringComparison.OrdinalIgnoreCase) ||
                    kv.Key.Contains("Material", StringComparison.OrdinalIgnoreCase) ||
                    text.Contains(".dds", StringComparison.OrdinalIgnoreCase) ||
                    text.Contains(".gtp", StringComparison.OrdinalIgnoreCase) ||
                    text.Contains(".gts", StringComparison.OrdinalIgnoreCase) ||
                    text.Contains(".lsf", StringComparison.OrdinalIgnoreCase) ||
                    text.Contains(".gr2", StringComparison.OrdinalIgnoreCase) ||
                    (text.Length == 36 && Guid.TryParse(text, out _));
                if (interesting)
                    Console.WriteLine($"{new string(' ', Math.Min(depth, 20) * 2)}{kv.Key} = {text}");
            }
            foreach (var child in node.Children)
            {
                foreach (var item in child.Value)
                {
                    var childPath = path + "/" + child.Key;
                    Walk(item, childPath, depth + 1);
                }
            }
        }
    }

    private static int FindBanks(string filePath, string? filter)
    {
        var resource = ResourceUtils.LoadResource(filePath, ResourceFormat.LSF, new ResourceLoadParameters());
        foreach (var bank in resource.Regions)
        {
            var bankName = bank.Value.RegionName ?? bank.Key;
            if (!bank.Value.Children.TryGetValue("Resource", out var resources))
                continue;
            foreach (var node in resources)
            {
                var a = node.Attributes;
                var id = Attr(a, "ID");
                var name = Attr(a, "Name");
                var source = Attr(a, "SourceFile");
                var haystack = $"{id} {name} {source}";
                if (!string.IsNullOrEmpty(filter) && !haystack.Contains(filter, StringComparison.OrdinalIgnoreCase))
                    continue;

                Console.WriteLine($"BANK {bankName}");
                Console.WriteLine($"  ID         = {id}");
                Console.WriteLine($"  Name       = {name}");
                Console.WriteLine($"  SourceFile = {source}");

                if (node.Children.TryGetValue("Objects", out var objects))
                {
                    foreach (var obj in objects)
                    {
                        Console.WriteLine(
                            $"  Object MaterialID={Attr(obj.Attributes, "MaterialID")} LOD={Attr(obj.Attributes, "LOD")} " +
                            $"Name={Attr(obj.Attributes, "Name")}");
                    }
                }
                if (node.Children.TryGetValue("Texture2DParameters", out var parameters))
                {
                    foreach (var p in parameters)
                    {
                        Console.WriteLine(
                            $"  Texture {Attr(p.Attributes, "ParameterName")} = {Attr(p.Attributes, "ID")} " +
                            $"Enabled={Attr(p.Attributes, "Enabled")}");
                    }
                }
                if (node.Children.TryGetValue("VirtualTextureParameters", out var virtualParameters))
                {
                    foreach (var p in virtualParameters)
                    {
                        Console.WriteLine(
                            $"  VirtualTexture {Attr(p.Attributes, "ParameterName")} = {Attr(p.Attributes, "ID")} " +
                            $"Enabled={Attr(p.Attributes, "Enabled")}");
                    }
                }
                if (node.Children.TryGetValue("TextureBanks", out var textureBanks))
                {
                    foreach (var t in textureBanks)
                        Console.WriteLine($"  TextureBank {Attr(t.Attributes, "ID")} = {Attr(t.Attributes, "SourceFile")}");
                }
            }
        }
        return 0;
    }

    private static int DumpMaterialParameters(string filePath)
    {
        var resource = ResourceUtils.LoadResource(filePath, ResourceFormat.LSF, new ResourceLoadParameters());
        if (!resource.Regions.TryGetValue("Material", out var material))
        {
            Console.Error.WriteLine("no Material region: " + filePath);
            return 1;
        }

        var kinds = new[]
        {
            "Texture2DParameters", "VirtualTextureParameters", "ScalarParameters",
            "VectorParameters", "Vector2Parameters", "Vector3Parameters",
        };
        foreach (var kind in kinds)
        {
            if (!material.Children.TryGetValue(kind, out var entries))
                continue;
            foreach (var entry in entries)
            {
                var a = entry.Attributes;
                var name = Attr(a, "ParameterName");
                var id = Attr(a, "ID");
                var value = Attr(a, "Value");
                var enabled = a.TryGetValue("Enabled", out var enabledNode) && enabledNode.Value is bool flag
                    ? (flag ? "True" : "False")
                    : string.Empty;
                Console.WriteLine($"{kind}\t{name}\t{id}\t{value}\t{enabled}");
            }
        }
        return 0;
    }

    private static int FindBankId(string pakPath, string id, string pathFilter)
    {
        using var pak = Open(pakPath);
        var scanned = 0;
        var matches = 0;
        foreach (var file in pak.Files)
        {
            if (!file.Name.EndsWith(".lsf", StringComparison.OrdinalIgnoreCase)) continue;
            if (!string.IsNullOrEmpty(pathFilter) && !file.Name.Contains(pathFilter, StringComparison.OrdinalIgnoreCase)) continue;
            scanned++;
            try
            {
                using var stream = file.CreateContentReader();
                var resource = ResourceUtils.LoadResource(stream, ResourceFormat.LSF, new ResourceLoadParameters());
                foreach (var region in resource.Regions)
                {
                    if (!region.Value.Children.TryGetValue("Resource", out var resources)) continue;
                    foreach (var node in resources)
                    {
                        if (!string.Equals(Attr(node.Attributes, "ID"), id, StringComparison.OrdinalIgnoreCase)) continue;
                        Console.WriteLine($"MATCH {file.Name} | {region.Key} | {Attr(node.Attributes, "Name")} | {Attr(node.Attributes, "SourceFile")}");
                        matches++;
                    }
                }
            }
            catch
            {
                // Not every LSF is a resource bank; unrelated game tables can be skipped.
            }
        }
        Console.WriteLine($"scanned={scanned} matches={matches}");
        return matches > 0 ? 0 : 1;
    }

    private static LSLib.Granny.Model.Root ReadGr2(string path)
    {
        var bytes = File.ReadAllBytes(path);
        Stream stream = null;
        try
        {
            // BG3 ships Granny v7 files whose sections are compressed with BitKnit2.
            // Normalize the sections in memory before handing them to LSLib.
            try
            {
                stream = StageSections.Open(bytes);
            }
            catch (InvalidDataException)
            {
                stream = new MemoryStream(bytes, writable: false);
            }

            var model = new LSLib.Granny.Model.Root();
            new LSLib.Granny.GR2.GR2Reader(stream).Read(model);
            return model;
        }
        finally
        {
            stream?.Dispose();
        }
    }

    private static int Gr2Info(string path)
    {
        var model = ReadGr2(path);
        Console.WriteLine($"meshes={model.Meshes.Count} skeletons={model.Skeletons?.Count ?? 0}");
        foreach (var mesh in model.Meshes)
        {
            var vertices = mesh.PrimaryVertexData.Vertices;
            var min = new OpenTK.Mathematics.Vector3(float.MaxValue, float.MaxValue, float.MaxValue);
            var max = new OpenTK.Mathematics.Vector3(float.MinValue, float.MinValue, float.MinValue);
            foreach (var v in vertices)
            {
                min = OpenTK.Mathematics.Vector3.ComponentMin(min, v.Position);
                max = OpenTK.Mathematics.Vector3.ComponentMax(max, v.Position);
            }
            var topo = mesh.PrimaryTopology;
            var tri = topo.Indices16 != null && topo.Indices16.Count > 0
                ? topo.Indices16.Count
                : topo.Indices.Count;
            Console.WriteLine(
                $"Mesh {mesh.Name}: vertices={vertices.Count} triangles={tri / 3} " +
                $"bounds=({min.X:F3},{min.Y:F3},{min.Z:F3})..({max.X:F3},{max.Y:F3},{max.Z:F3}) " +
                $"size=({max.X - min.X:F3},{max.Y - min.Y:F3},{max.Z - min.Z:F3})");
        }
        return 0;
    }

    private static int Gr2ToMeshBin(string input, string output)
    {
        var model = ReadGr2(input);
        Directory.CreateDirectory(Path.GetDirectoryName(Path.GetFullPath(output))!);
        EquipmentMesh.Write(model, output);
        Console.WriteLine($"wrote {output} ({new FileInfo(output).Length} bytes, {model.Meshes.Count} meshes)");
        return 0;
    }

    private static int FindGtsEntries(string path, string? filter)
    {
        using var set = new VirtualTileSet(path);
        var entries = set.FourCCMetadata.ExtractTextureMetadata();
        Console.WriteLine($"entries={entries.Count} pages={set.PageFileInfos.Count} pagePath={set.PagePath}");
        foreach (var entry in entries)
        {
            if (!string.IsNullOrEmpty(filter) && !entry.Name.Contains(filter, StringComparison.OrdinalIgnoreCase))
                continue;
            Console.WriteLine($"{entry.Name}\t{entry.X},{entry.Y}\t{entry.Width}x{entry.Height}");
        }
        return 0;
    }

    private static string Attr(Dictionary<string, NodeAttribute> attributes, string key)
    {
        if (!attributes.TryGetValue(key, out var value) || value?.Value == null)
            return string.Empty;
        return value.Value.ToString() ?? string.Empty;
    }

    private static int DumpTypes(string? filter)
    {
        var asm = typeof(PackageReader).Assembly;
        foreach (var t in asm.GetExportedTypes().Where(t => filter == null || t.FullName!.Contains(filter, StringComparison.OrdinalIgnoreCase)).OrderBy(t => t.FullName))
        {
            Console.WriteLine("TYPE " + t.FullName + " : " + t.BaseType?.FullName);
            foreach (var m in t.GetMembers(BindingFlags.Public | BindingFlags.Instance | BindingFlags.Static | BindingFlags.DeclaredOnly))
            {
                try { Console.WriteLine("  " + m.MemberType + " " + m); }
                catch { }
            }
        }
        return 0;
    }
}
