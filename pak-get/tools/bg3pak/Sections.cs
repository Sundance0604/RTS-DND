// In-memory normalization for LSLib. Input and output are local streams only.
using Knit.Compression;

public static class StageSections {
    const int Limit = 256 * 1024 * 1024;
    public static MemoryStream Open(byte[] bytes) {
        int Field(int pos) => BitConverter.ToInt32(bytes, pos);
        if (bytes.Length < 104 || bytes.Length > Limit || Field(32)!=7 || Field(36)!=bytes.Length)
            throw new InvalidDataException("GR2 v7 header");
        int sections = checked(32 + Field(44)), count = Field(48);
        if (sections!=104 || count<1 || count>64 || sections+count*44>bytes.Length)
            throw new InvalidDataException("GR2 section range");
        var output = new MemoryStream();
        output.Write(bytes,0,sections+count*44);
        void Set(int pos,int value) => BitConverter.TryWriteBytes(output.GetBuffer().AsSpan(pos,4),value);
        int Append(int from,int size,int length,int compression) {
            // Some exporters align empty fixup offsets past the final byte.
            if (length==0 && size==0) return (int)output.Position;
            if (from<0 || size<0 || length<0 || size>bytes.Length-from || output.Length+length>Limit)
                throw new InvalidDataException("GR2 payload size");
            while (output.Position%4!=0) output.WriteByte(0);
            int offset=(int)output.Position;
            if (length==0) return offset;
            if (compression==0 && size==length) output.Write(bytes,from,size);
            else if (compression==4) {
                var decoded = new byte[length];
                if (GrannyBitKnitCompression.Decompress(bytes.AsSpan(from,size),decoded)!=length)
                    throw new InvalidDataException("BitKnit2 section truncated");
                output.Write(decoded);
            } else throw new InvalidDataException("Unsupported GR2 compression "+compression);
            return offset;
        }
        for (int i=0; i<count; i++) {
            int row=sections+i*44, mode=Field(row), length=Field(row+12);
            Set(row,0);
            Set(row+4,Append(Field(row+4),Field(row+8),length,mode));
            Set(row+8,length);
            foreach(int rel in new int[]{28,36}) {
                int offset=Field(row+rel), raw=checked(Field(row+rel+4)*(rel==28 ? 12 : 16));
                int packed=raw;
                if (raw!=0 && mode==4) {
                    packed=Field(offset);
                    offset=checked(offset+4);
                }
                Set(row+rel,Append(offset,packed,raw,mode));
            }
        }
        Set(36,(int)output.Length);
        output.Position=0;
        return output;
    }
}
