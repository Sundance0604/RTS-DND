// Build a new 1.30-compatible scenario from scratch. Only game asset IDs are referenced.
// Compile with .NET Framework 4 (x86) for the SFmpq library supplied with World Editor.
using System;
using System.IO;
using System.Text;
using System.Linq;
using System.Runtime.InteropServices;

static class Pack {
    const string Dll = "sfmpq.dll";
    [DllImport("kernel32.dll", CharSet=CharSet.Unicode)] static extern IntPtr LoadLibrary(string file);
    [DllImport(Dll)] static extern int MpqOpenArchiveForUpdate(string path, int flags, int limit);
    [DllImport(Dll)] static extern int MpqAddFileToArchive(int h,string local,string name,int flags);
    [DllImport(Dll)] static extern int MpqCloseUpdatedArchive(int h,int unused);
    [DllImport(Dll)] static extern int SFileOpenArchive(string file,int priority,int flags,out int h);
    [DllImport(Dll)] static extern int SFileOpenFileEx(int h,string name,int scope,out int file);
    [DllImport(Dll)] static extern int SFileGetFileSize(int file,IntPtr high);
    [DllImport(Dll)] static extern int SFileReadFile(int file,byte[] buf,int size,out int read,IntPtr overlapped);
    [DllImport(Dll)] static extern int SFileCloseFile(int file);
    [DllImport(Dll)] static extern int SFileCloseArchive(int h);

    const int Size=32, Flags=0xC860;
    const string Title="D20  |  三人小队";
    static void Raw(this BinaryWriter w,string s){w.Write(Encoding.UTF8.GetBytes(s));}
    static void Z(this BinaryWriter w,string s){w.Raw(s); w.Write((byte)0);}
    static void I(this BinaryWriter w,params int[] a){foreach(int n in a)w.Write(n);}
    static void F(this BinaryWriter w,params float[] a){foreach(float n in a)w.Write(n);}
    static void Write(string name, Action<BinaryWriter> action) {
        using(var w=new BinaryWriter(File.Create(name))) action(w);
    }
    static void Info(BinaryWriter w) {
        w.I(25,1,6060);
        w.Z(Title);w.Z("D20 Skirmish");w.Z("战士、法师、盗贼。普攻和雷击共用 D20 命中检定。"); w.Z("1");
        w.F(-1536,-1280,1536,1280,-1536,1280,1536,-1280);
        w.I(4,4,6,6,24,20,Flags);w.Raw("L");w.I(-1);
        w.Z("");w.Z("你指挥蓝队。普攻与雷击均以 D20 + 加值对抗目标 AC。|n|nEsc 暂停或继续，暂停时选中队员，输入 -1、-2、-3 指定敌方战士、法师或盗贼。");
        w.Z(Title);w.Z("3 v 3    /    D20");w.I(0);
        w.Z("");w.Z("");w.Z("");w.Z("");
        w.I(0);w.F(3000,5000,0.5f);w.I(unchecked((int)0xFF000000),0);
        w.Z("Default");w.Raw("L");w.I(-1);
        w.I(2);
        for(int i=0;i<2;i++) {
            w.I(i, i+1, 1, 1);w.Z(i==0?"蓝方":"红方");w.F(i==0?-288:288,0);w.I(0,0);
        }
        w.I(2,0,1);w.Z("蓝方");w.I(0,2);w.Z("红方");
        w.I(0,0,0,0);
    }
    static void Terrain(BinaryWriter w) {
        w.Raw("W3E!");w.I(11);w.Raw("L");w.I(1,6);
        w.Raw("LdrtLdroLdrgLrokLgrsLgrd");w.I(2);w.Raw("CLdiCLgr");
        w.I(Size+1,Size+1);w.F(-2048,-2048);
        Random rng=new Random(1215);
        for(int y=-16;y<=16;y++) for(int x=-16;x<=16;x++) {
            double r=Math.Sqrt(x*x+y*y);
            int tile = r<5.1 ? 2 : r<6.2 ? 3 : r<7 ? 4 : rng.Next(3)==0?5:4;
            if(r>6.5 && (x==0 || y==0)) tile=2;
            if(r<4.6 && (x==0 || y==0)) tile=0;
            int h=8192;
            w.Write((ushort)h);
            w.Write((ushort)(8192 | (x< -12||x>=12||y< -10||y>=10 ? 0x4000:0)));
            w.Write((byte)tile); w.Write((byte)rng.Next(0,5));w.Write((byte)0x02);
        }
    }
    static void Main(string[] args) {
        if (args.Length!=1 || !Path.IsPathRooted(args[0]) || LoadLibrary(args[0])==IntPtr.Zero)
            throw new Exception("Cannot load World Editor SFmpq.dll (x86)");
        Write("war3map.w3i", Info);
        Write("war3map.w3e", Terrain);
        // Only these three stock heroes participate in the encounter.
        Write("war3map.w3u", w=>{
            w.I(2,3);
            foreach(string id in new[]{"Hmkg","Hamg","Ewar"}) {
                w.Raw(id); w.I(0,3);
                w.Raw("uhpr"); w.I(2); w.F(0); w.I(0);
                w.Raw("uhrt"); w.I(3); w.Z("none"); w.I(0);
                w.Raw("uhab"); w.I(3); w.Z(""); w.I(0);
            }
            w.I(0);
        });
        Write("war3map.wpm", w=>{w.Raw("MP3W");w.I(0,128,128);
            for(int y=0;y<128;y++)for(int x=0;x<128;x++)
                w.Write((byte)(x<16||x>=112||y<24||y>=104?14:0));});
        Write("war3map.doo",w=>{w.Raw("W3do");w.I(8,11,0,0,0);});
        Write("war3mapUnits.doo",w=>{w.Raw("W3do");w.I(8,11,0);});
        Write("war3map.shd",w=>w.Write(new byte[128*128]));
        Write("war3map.wts",w=>w.Raw("\r\n"));
        string[] list={"war3map.w3i","war3map.w3e","war3map.w3u","war3map.wpm","war3map.doo","war3mapUnits.doo","war3map.shd","war3map.wts","war3map.j"};
        string tmp="payload.mpq";
        int a=MpqOpenArchiveForUpdate(tmp,9,32);
        if(a==0 || a==-1) throw new IOException(tmp);
        try {
            foreach(string file in list) if (MpqAddFileToArchive(a,file,file,0)==0) throw new IOException(file);
        } finally { MpqCloseUpdatedArchive(a,0); }
        string map="D20Skirmish.w3x";
        Write(map,w=>{
            w.Raw("HM3W");w.I(0);w.Z(Title);w.I(Flags,2);
            w.Write(new byte[512-w.BaseStream.Position]);w.Write(File.ReadAllBytes(tmp));
        });
        if(SFileOpenArchive(map,0,0,out a)==0) throw new IOException("Invalid archive");
        try {
            foreach(string file in list) {
                int h,read;
                if(SFileOpenFileEx(a,file,0,out h)==0) throw new IOException("Missing "+file);
                try {
                    byte[] buf=new byte[SFileGetFileSize(h,IntPtr.Zero)];
                    if(SFileReadFile(h,buf,buf.Length,out read,IntPtr.Zero)==0 || read!=buf.Length || !buf.SequenceEqual(File.ReadAllBytes(file)))
                        throw new IOException("Mismatch "+file);
                } finally { SFileCloseFile(h); }
            }
        } finally { SFileCloseArchive(a); }
        Console.WriteLine("Archive verified: all {0} entries match their sources.",list.Length);
    }
}
