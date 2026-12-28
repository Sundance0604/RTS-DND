// Shared by the equipment importer and the in-memory scene reader.
using System;
using System.IO;
using LSLib.Granny.Model;

public static class EquipmentMesh {
    public static void Write(Root model, string path) {
        using var output = File.Create(path);
        WriteModel(model, output);
    }
    public static string ForScene(Root model) {
        using var stream = new MemoryStream();
        WriteModel(model, stream);
        return Convert.ToBase64String(stream.ToArray());
    }
    private static void WriteModel(Root model, Stream output) {
        using var w = new BinaryWriter(output, System.Text.Encoding.UTF8, true);
        w.Write(model.Meshes.Count);
        foreach (var m in model.Meshes) {
            var vertices = m.PrimaryVertexData.Vertices;
            var topo = m.PrimaryTopology;
            int size = vertices.Count;
            w.Write(size);
            foreach (var v in vertices) {
                w.Write(v.Position.X); w.Write(v.Position.Y); w.Write(v.Position.Z);
            }
            foreach (var v in vertices) {
                w.Write(v.Normal.X); w.Write(v.Normal.Y); w.Write(v.Normal.Z);
            }
            foreach (var v in vertices) {
                w.Write(v.TextureCoordinates0.X); w.Write(v.TextureCoordinates0.Y);
            }
            foreach (var v in vertices) {
                var t = v.Tangent;
                w.Write(t.X); w.Write(t.Y); w.Write(t.Z);
                var b = OpenTK.Mathematics.Vector3.Cross(v.Normal, t);
                w.Write(OpenTK.Mathematics.Vector3.Dot(b, v.Binormal) < 0 ? -1f : 1f);
            }
            bool small = topo.Indices16 != null && topo.Indices16.Count > 0;
            int count = small ? topo.Indices16.Count : topo.Indices.Count;
            if (size == 0 || count == 0 || count % 3 != 0) throw new InvalidDataException("Empty or invalid triangle list");
            w.Write(count);
            for (int j=0; j<count; j+=3) {
                int a = small ? topo.Indices16[j] : topo.Indices[j];
                int b = small ? topo.Indices16[j+1] : topo.Indices[j+1];
                int c = small ? topo.Indices16[j+2] : topo.Indices[j+2];
                var cross = OpenTK.Mathematics.Vector3.Cross(vertices[b].Position-vertices[a].Position, vertices[c].Position-vertices[a].Position);
                bool reverse = OpenTK.Mathematics.Vector3.Dot(cross, vertices[a].Normal) > 0;
                w.Write(a); w.Write(reverse ? c : b); w.Write(reverse ? b : c);
            }
        }
    }
}
