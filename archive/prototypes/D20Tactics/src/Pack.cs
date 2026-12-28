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
    const string Title="D20  |  战术暂停  1.2";
    static void Raw(this BinaryWriter w,string s){w.Write(Encoding.UTF8.GetBytes(s));}
    static void Z(this BinaryWriter w,string s){w.Raw(s); w.Write((byte)0);}
    static void I(this BinaryWriter w,params int[] a){foreach(int n in a)w.Write(n);}
    static void F(this BinaryWriter w,params float[] a){foreach(float n in a)w.Write(n);}
    static void Write(string name, Action<BinaryWriter> action) {
        using(var w=new BinaryWriter(File.Create(name))) action(w);
    }
    static void Info(BinaryWriter w) {
        w.I(25,1,6060);
        w.Z(Title);w.Z("D20 Tactics");w.Z("战士、法师、刺客。战术暂停与六个主动技能。"); w.Z("1");
        w.F(-1536,-1280,1536,1280,-1536,1280,1536,-1280);
        w.I(4,4,6,6,24,20,Flags);w.Raw("L");w.I(-1);
        w.Z("");w.Z("你指挥蓝队。Esc 暂停或继续。暂停时右键移动、攻击，单选队员后按 Q、W 或点击技能图标。|n|n每人保留最后一道指令。开战后自动执行。");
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
    // v2 ability modifications have two extra integers (level and data column).
    // A point spell starts with an instant command. JASS handles the aiming cursor
    // and world click, before any native ground-target validation can take place.
    static void Skill(BinaryWriter w,string id,int slot,string order,int target,int range,
                      int area,string icon,string name,string help) {
        w.Raw("ANcl");w.Raw(id);
        long pos=w.BaseStream.Position;
        w.I(0);
        int n=0;
        Action<string,int,int,object> field=(key,level,column,value)=>{
            n++;
            w.Raw(key);
            w.I(value is int ? 0 : value is float ? 1 : 3,level,column);
            if(value is int) w.I((int)value);
            else if(value is float) w.F((float)value);
            else w.Z((string)value);
            w.Raw(id);
        };
        string hotkey=slot==0?"Q":"W";
        field("anam",0,0,name);
        field("aher",0,0,0);
        field("alev",0,0,1);
        field("arlv",0,0,1);
        field("abpx",0,0,slot);
        field("abpy",0,0,2);
        field("ahky",0,0,hotkey);
        field("aart",0,0,@"ReplaceableTextures\CommandButtons\BTN"+icon+".blp");
        field("atp1",1,0,name+"  [|cffffd580"+hotkey+"|r]");
        field("aub1",1,0,help);
        field("amcs",1,0,0);
        field("aran",1,0,(float)range);
        field("aani",0,0,"spell");
        foreach(string k in new[]{"acat","atat","aeat","asat","aaea"})
            field(k,0,0,"");
        field("acdn",1,0,0f);
        field("aare",1,0,(float)area);
        field("atar",1,0,target==1?"air,ground,enemy":"");
        field("Ncl1",1,1,0f);
        field("Ncl2",1,2,target);
        field("Ncl3",1,3,1);
        field("Ncl4",1,4,0f);
        field("Ncl5",1,5,0);
        field("Ncl6",1,6,order);
        long end=w.BaseStream.Position;
        w.BaseStream.Position=pos;w.I(n);w.BaseStream.Position=end;
    }
    static void Skills(BinaryWriter w) {
        w.I(2,0,6);
        Skill(w,"A0TQ",0,"thunderbolt",1,600,0,"StormBolt","风暴之锤","选择敌人。D20+6 命中造成 12 点伤害并眩晕 1.5 秒。冷却 7 秒。");
        Skill(w,"A0TW",1,"thunderclap",0,0,300,"Thunderclap","雷霆一击","敲击地面。周围 300 范围内逐人检定，D20+6 命中造成 10 点伤害并减速 2 秒。冷却 8 秒。");
        Skill(w,"A0MQ",0,"stomp",0,0,0,"Blizzard","冰风暴","左键选地面，Esc 取消。射程 800，半径 260，逐人先投 D20+7。命中 16 点，未中 8 点。冷却 8 秒。");
        Skill(w,"A0MW",1,"waterelemental",0,0,0,"SummonWaterElemental","召唤水元素","召唤一个可操控的水元素参战 15 秒。普攻 D20+5，命中造成 5 点伤害。冷却 18 秒。");
        Skill(w,"A0RQ",0,"fanofknives",0,0,350,"FanOfKnives","刀扇","周围 350 范围内逐人检定，D20+7 命中造成 13 点伤害，未中无伤害。冷却 6 秒。");
        Skill(w,"A0RW",1,"roar",0,0,0,"Blink","闪烁","左键选择落点，Esc 取消。最远闪烁 600，超出时按方向截短，无需检定。冷却 5 秒。");
    }
    // Uncompressed BGRA, 512 square. The ring at texture radius 240 is mapped
    // to the exact gameplay radius. Transparent borders avoid image edge bleed.
    static void Reticle(BinaryWriter w) {
        w.Write(new byte[]{0,0,2,0,0,0,0,0,0,0,0,0,0,2,0,2,32,8});
        for(int y=0; y<512; y++) for(int x=0; x<512; x++) {
            double dx=x-255.5, dy=y-255.5, r=Math.Sqrt(dx*dx+dy*dy);
            double angle=Math.Atan2(dy,dx);
            double alpha=r<240 ? 23+23*Math.Pow(r/240,4) : 0;
            if(Math.Abs(r-240)<2.6) alpha=248;
            if(Math.Abs(r-230)<1.1) alpha=155;
            if(r>217 && r<240 && Math.Cos(angle*16)>.992) alpha=225;
            if(Math.Abs(r-16)<2 || (r<32 && Math.Min(Math.Abs(dx),Math.Abs(dy))<1.8)) alpha=255;
            if(r>242 && r<250) alpha=100*(250-r)/8;
            w.Write((byte)255);w.Write((byte)255);w.Write((byte)255);w.Write((byte)alpha);
        }
    }
    static void Main(string[] args) {
        if (args.Length!=1 || !Path.IsPathRooted(args[0]) || LoadLibrary(args[0])==IntPtr.Zero)
            throw new Exception("Cannot load World Editor SFmpq.dll (x86)");
        Write("war3map.w3i", Info);
        Write("war3map.w3e", Terrain);
        Write("war3map.w3a", Skills);
        Write("TacticsAim.tga", Reticle);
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
        string[] list={"war3map.w3i","war3map.w3e","war3map.w3u","war3map.w3a","war3map.wpm","war3map.doo","war3mapUnits.doo","war3map.shd","war3map.wts","war3map.j","TacticsAim.tga"};
        string tmp="payload.mpq";
        int a=MpqOpenArchiveForUpdate(tmp,9,32);
        if(a==0 || a==-1) throw new IOException(tmp);
        try {
            foreach(string file in list) if (MpqAddFileToArchive(a,file,file,0)==0) throw new IOException(file);
        } finally { MpqCloseUpdatedArchive(a,0); }
        string map="D20Tactics.w3x";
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
