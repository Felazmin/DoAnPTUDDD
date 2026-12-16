using Microsoft.EntityFrameworkCore;
using System.Buffers.Binary;
namespace SportMatchAPI.Data;

public sealed class DirectConversation {
    public Guid Id {get;set;} public Guid UserA {get;set;} public Guid UserB {get;set;}
    public DateTimeOffset UpdatedAt {get;set;} public long ReadA {get;set;} public long ReadB {get;set;} public byte[] Revision {get;set;}=[];
}
public sealed class DirectMessage {
    public long Sequence {get;set;} public Guid Id {get;set;} public Guid ConversationId {get;set;}
    public Guid SenderId {get;set;} public Guid ReceiverId {get;set;} public string Text {get;set;}="";
    public Guid? FileId {get;set;} public DateTimeOffset CreatedAt {get;set;} public DateTimeOffset? ReadAt {get;set;}
}
public sealed class ChatFile {
    public Guid Id {get;set;} public Guid OwnerId {get;set;} public Guid ConversationId {get;set;} public string FileName {get;set;}=""; public string Kind {get;set;}="";
    public string Hash {get;set;}=""; public string ContentType {get;set;}=""; public int Bytes {get;set;}
    public int? DurationMillis {get;set;} public DateTimeOffset CreatedAt {get;set;}
}
public sealed class VenueFavorite { public Guid UserId {get;set;} public string VenueId {get;set;}=""; public DateTimeOffset CreatedAt {get;set;} }
public sealed class CommunicationPreference { public Guid UserId {get;set;} public bool ReminderEnabled {get;set;} public int ReminderMinutes {get;set;}=60; public byte[] Revision {get;set;}=[]; }
public sealed class CommunicationAction { public Guid Id {get;set;} public Guid ActorId {get;set;} public string Operation {get;set;}=""; public string Hash {get;set;}=""; public string Response {get;set;}=""; }
// Deleted rows remain as event tombstones; the unique key prevents worker/domain retries resurrecting them.
public sealed class UserNotice {
    public Guid Id {get;set;}=Guid.NewGuid(); public long Sequence {get;set;} public Guid RecipientId {get;set;} public string EventKey {get;set;}=""; public string ReferenceKind {get;set;}="";
    public string Kind {get;set;}=""; public string ReferenceId {get;set;}=""; public string Title {get;set;}="";
    public string Message {get;set;}=""; public DateTimeOffset CreatedAt {get;set;}
    public DateTimeOffset? ReadAt {get;set;} public DateTimeOffset? DeletedAt {get;set;}
}
public static class CommunicationModels {
    public static Task Lock(SportMatchDbContext db,string resource,CancellationToken ct=default)=>db.Database.ExecuteSqlInterpolatedAsync($"DECLARE @r int; EXEC @r=sys.sp_getapplock @Resource={"SportMatch:communication:"+resource},@LockMode='Exclusive',@LockOwner='Transaction',@LockTimeout=10000; IF @r<0 THROW 51008,'Communication busy. Retry.',1;",ct);
    public static string Canonical(string id) { while(id.StartsWith("api:",StringComparison.OrdinalIgnoreCase))id=id[4..]; return id=="cong-thuong"?"cong-thuong-api":id; }
    public static void Configure(ModelBuilder m) {
        m.Entity<DirectConversation>(e=>{e.HasKey(x=>x.Id);e.Property(x=>x.Revision).IsRowVersion();e.HasIndex(x=>new{x.UserA,x.UserB}).IsUnique();e.HasOne<ApiUser>().WithMany().HasForeignKey(x=>x.UserA).OnDelete(DeleteBehavior.Restrict);e.HasOne<ApiUser>().WithMany().HasForeignKey(x=>x.UserB).OnDelete(DeleteBehavior.Restrict);e.ToTable(t=>t.HasCheckConstraint("CK_DirectPair","[UserA]<>[UserB]"));});
        m.Entity<DirectMessage>(e=>{e.HasKey(x=>x.Id);e.Property(x=>x.Sequence).UseIdentityColumn();e.HasIndex(x=>x.Sequence).IsUnique();e.Property(x=>x.Text).HasMaxLength(2000);e.HasIndex(x=>new{x.ConversationId,x.Sequence});e.HasIndex(x=>new{x.ReceiverId,x.ReadAt});e.HasOne<DirectConversation>().WithMany().HasForeignKey(x=>x.ConversationId).OnDelete(DeleteBehavior.Restrict);e.HasOne<ApiUser>().WithMany().HasForeignKey(x=>x.SenderId).OnDelete(DeleteBehavior.Restrict);e.HasOne<ApiUser>().WithMany().HasForeignKey(x=>x.ReceiverId).OnDelete(DeleteBehavior.Restrict);e.HasOne<ChatFile>().WithMany().HasForeignKey(x=>x.FileId).OnDelete(DeleteBehavior.Restrict);e.HasIndex(x=>x.FileId).IsUnique().HasFilter("[FileId] IS NOT NULL");e.ToTable(t=>t.HasCheckConstraint("CK_DirectMessage","[SenderId]<>[ReceiverId] AND (LEN([Text]) BETWEEN 1 AND 2000 OR [FileId] IS NOT NULL)"));});
        m.Entity<ChatFile>(e=>{e.HasKey(x=>x.Id);e.Property(x=>x.FileName).HasMaxLength(120);e.HasOne<DirectConversation>().WithMany().HasForeignKey(x=>x.ConversationId).OnDelete(DeleteBehavior.Restrict);e.Property(x=>x.Kind).HasMaxLength(10);e.Property(x=>x.Hash).HasMaxLength(64);e.Property(x=>x.ContentType).HasMaxLength(32);e.HasIndex(x=>new{x.OwnerId,x.Kind});e.HasOne<ApiUser>().WithMany().HasForeignKey(x=>x.OwnerId).OnDelete(DeleteBehavior.Restrict);e.ToTable(t=>t.HasCheckConstraint("CK_ChatFile","([Kind]='image' AND [Bytes] BETWEEN 1 AND 400000 AND [DurationMillis] IS NULL AND [ContentType] IN ('image/png','image/jpeg')) OR ([Kind]='voice' AND [Bytes] BETWEEN 44 AND 700000 AND [DurationMillis] BETWEEN 500 AND 21000 AND [ContentType]='audio/wav')"));});
        m.Entity<VenueFavorite>(e=>{e.HasKey(x=>new{x.UserId,x.VenueId});e.Property(x=>x.VenueId).HasMaxLength(80);e.HasOne<ApiUser>().WithMany().HasForeignKey(x=>x.UserId).OnDelete(DeleteBehavior.Restrict);});
        m.Entity<CommunicationPreference>(e=>{e.HasKey(x=>x.UserId);e.Property(x=>x.Revision).IsRowVersion();e.HasOne<ApiUser>().WithMany().HasForeignKey(x=>x.UserId).OnDelete(DeleteBehavior.Restrict);e.ToTable(t=>t.HasCheckConstraint("CK_ReminderMinutes","[ReminderMinutes] IN (1,15,30,60)"));});
        m.Entity<CommunicationAction>(e=>{e.HasKey(x=>x.Id);e.Property(x=>x.Operation).HasMaxLength(200);e.Property(x=>x.Hash).HasMaxLength(64);e.HasOne<ApiUser>().WithMany().HasForeignKey(x=>x.ActorId).OnDelete(DeleteBehavior.Restrict);});
        m.Entity<UserNotice>(e=>{e.HasKey(x=>x.Id);e.Property(x=>x.Sequence).UseIdentityColumn();e.HasIndex(x=>x.Sequence).IsUnique();e.Property(x=>x.ReferenceKind).HasMaxLength(40);e.Property(x=>x.EventKey).HasMaxLength(180);e.Property(x=>x.Kind).HasMaxLength(60);e.Property(x=>x.ReferenceId).HasMaxLength(80);e.Property(x=>x.Title).HasMaxLength(150);e.Property(x=>x.Message).HasMaxLength(2000);e.HasIndex(x=>new{x.RecipientId,x.EventKey}).IsUnique();e.HasIndex(x=>new{x.RecipientId,x.DeletedAt,x.Id});e.HasOne<ApiUser>().WithMany().HasForeignKey(x=>x.RecipientId).OnDelete(DeleteBehavior.Restrict);});
    }
    public static int Voice(byte[] b) {
        static bool Tag(byte[] a,int p,string s)=>a.AsSpan(p,4).SequenceEqual(System.Text.Encoding.ASCII.GetBytes(s));
        if(b.Length<44||b.Length>700000||!Tag(b,0,"RIFF")||!Tag(b,8,"WAVE")||BinaryPrimitives.ReadUInt32LittleEndian(b.AsSpan(4))+8L!=b.Length)throw new InvalidDataException("Invalid WAV.");
        int p=12,chunks=0; uint? rate=null,payload=null;
        while(p<b.Length){
            if(p+8>b.Length||++chunks>32)throw new InvalidDataException("Invalid WAV chunks.");
            uint n=BinaryPrimitives.ReadUInt32LittleEndian(b.AsSpan(p+4));int start=p+8;
            if(n>b.Length-start)throw new InvalidDataException("Truncated WAV.");
            if(Tag(b,p,"fmt ")){
                if(rate!=null||n<16||BinaryPrimitives.ReadUInt16LittleEndian(b.AsSpan(start))!=1||BinaryPrimitives.ReadUInt16LittleEndian(b.AsSpan(start+2))!=1||BinaryPrimitives.ReadUInt16LittleEndian(b.AsSpan(start+12))!=2||BinaryPrimitives.ReadUInt16LittleEndian(b.AsSpan(start+14))!=16)throw new InvalidDataException("WAV must be PCM16 mono.");
                rate=BinaryPrimitives.ReadUInt32LittleEndian(b.AsSpan(start+4));if(rate<8000||rate>48000||BinaryPrimitives.ReadUInt32LittleEndian(b.AsSpan(start+8))!=rate*2)throw new InvalidDataException("Invalid WAV rate.");
            }else if(Tag(b,p,"data")){if(payload!=null||(n&1)!=0)throw new InvalidDataException("Invalid WAV data.");payload=n;}
            p=start+(int)n+(int)(n&1);
        }
        if(p!=b.Length||rate==null||payload==null)throw new InvalidDataException("Incomplete WAV.");
        int ms=(int)(payload.Value*1000L/(rate.Value*2));if(ms<500||ms>21000)throw new InvalidDataException("WAV duration must be 500..21000ms.");return ms;
    }
}


