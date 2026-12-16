using System.Buffers.Binary;
using System.IO.Compression;
using System.Security.Cryptography;
namespace SportMatchAPI.Data;

public sealed class MediaFile
{
    public Guid Id { get; set; }
    public Guid OwnerId { get; set; }
    public string? VenueId { get; set; }
    public required string Kind { get; set; }
    public required string FileName { get; set; }
    public required string ContentType { get; set; }
    public required string Hash { get; set; }
    public long Bytes { get; set; }
    public DateTimeOffset CreatedAt { get; set; }
    public DateTimeOffset? DeletedAt { get; set; }
    public byte[] Revision { get; set; } = [];
}
public interface IMediaStore
{
    Task SaveNew(Guid id, byte[] bytes, CancellationToken ct);
    Stream? Open(Guid id);
    void Delete(Guid id);
}
public sealed class LocalMediaStore(IWebHostEnvironment env, IConfiguration config, ILogger<LocalMediaStore> logger) : IMediaStore
{
    readonly string root = Path.GetFullPath(config["Media:Root"] ?? Path.Combine(env.ContentRootPath, "App_Data", "uploads"));
    string PathFor(Guid id) => Path.Combine(root, id.ToString("N") + ".bin");
    public async Task SaveNew(Guid id, byte[] bytes, CancellationToken ct)
    {
        Directory.CreateDirectory(root); var temp = Path.Combine(root, ".pending-" + Guid.NewGuid().ToString("N"));
        try { await using (var file = new FileStream(temp, FileMode.CreateNew, FileAccess.Write, FileShare.None, 65536, true)) { await file.WriteAsync(bytes, ct); await file.FlushAsync(ct); } File.Move(temp, PathFor(id), false); }
        finally { if (File.Exists(temp)) File.Delete(temp); }
    }
    public Stream? Open(Guid id) { try { return new FileStream(PathFor(id), FileMode.Open, FileAccess.Read, FileShare.Read | FileShare.Delete, 65536, true); } catch (FileNotFoundException) { return null; } catch (DirectoryNotFoundException) { return null; } }
    public void Delete(Guid id) { try { File.Delete(PathFor(id)); } catch (IOException) { logger.LogWarning("Media cleanup deferred for {Id}", id); } catch (UnauthorizedAccessException) { logger.LogWarning("Media cleanup denied for {Id}", id); } }
}
public static class MediaValidation
{
    public const int ImageLimit = 5 * 1024 * 1024, DocumentLimit = 10 * 1024 * 1024;
    public static (string Mime, string Name) Check(byte[] data, string name, string kind)
    {
        name = name.Replace('\\', '/').Split('/').Last(); name = new string(name.Where(c => !char.IsControl(c)).ToArray()).Trim();
        if (name.Length is < 1 or > 120) throw new InvalidDataException("Tên tệp cần từ 1 đến 120 ký tự.");
        var ext = Path.GetExtension(name).ToLowerInvariant(); var legal = kind == "legal_document";
        if (data.Length == 0 || data.Length > (legal && ext == ".pdf" ? DocumentLimit : ImageLimit)) throw new InvalidDataException(legal ? "Giấy tờ tối đa 10 MB; ảnh tối đa 5 MB." : "Ảnh tối đa 5 MB.");
        if (ext == ".png" && Png(data)) return ("image/png", name);
        if (ext is ".jpg" or ".jpeg" && Jpeg(data)) return ("image/jpeg", name);
        if (legal && ext == ".pdf" && data.Length >= 16 && data.AsSpan(0, 5).SequenceEqual("%PDF-"u8) && System.Text.Encoding.ASCII.GetString(data.AsSpan(Math.Max(0, data.Length - 1024))).Contains("%%EOF")) return ("application/pdf", name);
        throw new InvalidDataException(legal ? "Chọn JPG, PNG hoặc PDF có nội dung hợp lệ." : "Chọn ảnh JPG hoặc PNG có nội dung hợp lệ.");
    }
    static bool Size(int w, int h) => w > 0 && h > 0 && w <= 8000 && h <= 8000 && (long)w * h <= 24000000;
    static uint Crc(ReadOnlySpan<byte> data) { uint crc = 0xffffffff; foreach (var b in data) { crc ^= b; for (var bit = 0; bit < 8; bit++) crc = (crc & 1) != 0 ? (crc >> 1) ^ 0xedb88320 : crc >> 1; } return crc ^ 0xffffffff; }
    static bool Png(byte[] bytes)
    {
        try
        {
            if (bytes.Length < 45 || !bytes.AsSpan(0, 8).SequenceEqual(new byte[] { 137, 80, 78, 71, 13, 10, 26, 10 })) return false;
            var pos = 8; int w = 0, h = 0, depth = 0, channels = 0; bool header = false, end = false; using var compressed = new MemoryStream();
            while (pos + 12 <= bytes.Length)
            {
                var n = BinaryPrimitives.ReadUInt32BigEndian(bytes.AsSpan(pos, 4)); if (n > bytes.Length - pos - 12) return false; var length = (int)n;
                var tag = System.Text.Encoding.ASCII.GetString(bytes, pos + 4, 4);
                if (Crc(bytes.AsSpan(pos + 4, length + 4)) != BinaryPrimitives.ReadUInt32BigEndian(bytes.AsSpan(pos + 8 + length, 4))) return false;
                if (!header && tag != "IHDR") return false;
                if (tag == "IHDR")
                {
                    if (header || length != 13) return false; header = true; w = BinaryPrimitives.ReadInt32BigEndian(bytes.AsSpan(pos + 8, 4)); h = BinaryPrimitives.ReadInt32BigEndian(bytes.AsSpan(pos + 12, 4));
                    depth = bytes[pos + 16]; var color = bytes[pos + 17]; channels = color switch { 0 => 1, 2 => 3, 3 => 1, 4 => 2, 6 => 4, _ => 0 };
                    if (!Size(w, h) || channels == 0 || depth is not (1 or 2 or 4 or 8 or 16) || color == 3 && depth == 16 || color is 2 or 4 or 6 && depth < 8 || bytes[pos + 18] != 0 || bytes[pos + 19] != 0 || bytes[pos + 20] != 0) return false;
                }
                else if (tag == "IDAT") { compressed.Write(bytes, pos + 8, length); }
                else if (tag == "IEND") { if (length != 0 || pos + 12 != bytes.Length) return false; end = true; break; }
                else if (tag.Length != 4 || char.IsUpper(tag[0]) && tag != "PLTE") return false;
                pos += length + 12;
            }
            if (!header || !end || compressed.Length == 0) return false; compressed.Position = 0; using var z = new ZLibStream(compressed, CompressionMode.Decompress);
            var row = ((long)w * channels * depth + 7) / 8; if ((row + 1) * h > 200000000) return false;
            var buffer = new byte[16384]; for (var y = 0; y < h; y++) { var filter = z.ReadByte(); if (filter < 0 || filter > 4) return false; var remaining = row; while (remaining > 0) { var read = z.Read(buffer, 0, (int)Math.Min(buffer.Length, remaining)); if (read == 0) return false; remaining -= read; } }
            return z.ReadByte() == -1;
        }
        catch (InvalidDataException) { return false; }
        catch (IOException) { return false; }
    }
    static bool Jpeg(byte[] bytes)
    {
        if (bytes.Length < 16 || bytes[0] != 255 || bytes[1] != 216 || bytes[^2] != 255 || bytes[^1] != 217) return false;
        var pos = 2; bool frame = false, scan = false;
        while (pos < bytes.Length)
        {
            if (bytes[pos++] != 255) return false; while (pos < bytes.Length && bytes[pos] == 255) pos++; if (pos >= bytes.Length) return false; var marker = bytes[pos++];
            if (marker == 217) return frame && scan && pos == bytes.Length;
            if (marker == 0 || marker == 216) return false; if (marker is >= 208 and <= 215) continue;
            if (pos + 2 > bytes.Length) return false; var n = (bytes[pos] << 8) | bytes[pos + 1]; if (n < 2 || pos + n > bytes.Length) return false;
            if (marker is 192 or 193 or 194) { if (n < 8 || bytes[pos + 2] != 8) return false; var h = (bytes[pos + 3] << 8) | bytes[pos + 4]; var w = (bytes[pos + 5] << 8) | bytes[pos + 6]; if (!Size(w, h)) return false; frame = true; }
            pos += n;
            if (marker == 218) { scan = true; while (pos + 1 < bytes.Length) { if (bytes[pos] != 255) { pos++; continue; } if (bytes[pos + 1] == 0 || bytes[pos + 1] is >= 208 and <= 215) { pos += 2; continue; } break; } }
        }
        return false;
    }
    public static string Hash(byte[] bytes) => Convert.ToHexString(SHA256.HashData(bytes));
}
