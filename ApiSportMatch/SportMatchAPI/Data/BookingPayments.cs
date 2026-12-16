using Microsoft.EntityFrameworkCore;
namespace SportMatchAPI.Data;

public sealed class OwnerBankAccount
{
    public Guid OwnerId { get; set; }
    public string Bank { get; set; } = "";
    public string Holder { get; set; } = "";
    public string Account { get; set; } = "";
    public bool Enabled { get; set; }
    public byte[] Revision { get; set; } = [];
}
public sealed class BookingTransfer
{
    public Guid BookingId { get; set; }
    public string Bank { get; set; } = "";
    public string Holder { get; set; } = "";
    public string Account { get; set; } = "";
    public string BankRevision { get; set; } = "";
    public string State { get; set; } = "awaiting_proof";
    public string ReviewNote { get; set; } = "";
    public Guid? CurrentProofId { get; set; }
}
public sealed class BookingProof
{
    public Guid Id { get; set; }
    public Guid BookingId { get; set; }
    public string FileName { get; set; } = "";
    public string ContentType { get; set; } = "";
    public string Hash { get; set; } = "";
    public int Size { get; set; }
    public DateTimeOffset CreatedAt { get; set; }
}
public sealed class BookingPaymentAction
{
    public Guid Id { get; set; }
    public Guid BookingId { get; set; }
    public Guid ActorId { get; set; }
    public bool Approve { get; set; }
    public string Note { get; set; } = "";
    public DateTimeOffset CreatedAt { get; set; }
}
public static class BookingPaymentModels
{
    public static void Configure(ModelBuilder m)
    {
        m.Entity<OwnerBankAccount>(e => {
            e.HasKey(x => x.OwnerId); e.Property(x => x.Bank).HasMaxLength(80);
            e.Property(x => x.Holder).HasMaxLength(100); e.Property(x => x.Account).HasMaxLength(30);
            e.Property(x => x.Revision).IsRowVersion();
            e.HasOne<ApiUser>().WithMany().HasForeignKey(x => x.OwnerId).OnDelete(DeleteBehavior.Restrict);
        });
        m.Entity<BookingTransfer>(e => {
            e.HasKey(x => x.BookingId); e.Property(x => x.Bank).HasMaxLength(80);
            e.Property(x => x.Holder).HasMaxLength(100); e.Property(x => x.Account).HasMaxLength(30);
            e.Property(x => x.BankRevision).HasMaxLength(64); e.Property(x => x.State).HasMaxLength(20);
            e.Property(x => x.ReviewNote).HasMaxLength(300);
            e.HasOne<Booking>().WithOne().HasForeignKey<BookingTransfer>(x => x.BookingId).OnDelete(DeleteBehavior.Restrict);
            e.ToTable(t => t.HasCheckConstraint("CK_BookingTransfer_State", "[State] IN ('awaiting_proof','pending','rejected','paid') AND ([State]='awaiting_proof' OR [CurrentProofId] IS NOT NULL)"));
        });
        m.Entity<BookingProof>(e => {
            e.HasKey(x => x.Id); e.HasIndex(x => x.BookingId);
            e.Property(x => x.FileName).HasMaxLength(120); e.Property(x => x.ContentType).HasMaxLength(40);
            e.Property(x => x.Hash).HasMaxLength(64);
            e.HasOne<Booking>().WithMany().HasForeignKey(x => x.BookingId).OnDelete(DeleteBehavior.Restrict);
            e.ToTable(t => t.HasCheckConstraint("CK_BookingProof_Size", "[Size] BETWEEN 1 AND 5242880 AND [ContentType] IN ('image/png','image/jpeg')"));
        });
        m.Entity<BookingPaymentAction>(e => {
            e.HasKey(x => x.Id); e.Property(x => x.Note).HasMaxLength(300);
            e.HasOne<Booking>().WithMany().HasForeignKey(x => x.BookingId).OnDelete(DeleteBehavior.Restrict);
            e.HasOne<ApiUser>().WithMany().HasForeignKey(x => x.ActorId).OnDelete(DeleteBehavior.Restrict);
        });
    }
    public static Task BankLock(SportMatchDbContext db, Guid owner, CancellationToken ct) =>
        db.Database.ExecuteSqlInterpolatedAsync($"DECLARE @r int; EXEC @r=sys.sp_getapplock @Resource={"SportMatch:bank:"+owner},@LockMode='Exclusive',@LockOwner='Transaction',@LockTimeout=10000; IF @r<0 THROW 51012,'Bank busy.',1;",ct);
    public static bool Open(Booking b) => b.CancelledAt is null && b.CancellationState != "requested" && b.PaidAt is null &&
        DateTimeOffset.UtcNow < new DateTimeOffset(b.Date.ToDateTime(TimeOnly.MinValue).AddHours(b.StartHour+b.Hours),TimeSpan.FromHours(7));
    public static void Touch(SportMatchDbContext db, Booking b) => db.Entry(b).Property(x => x.ContactName).IsModified = true;
    public static string Reference(Guid id) => "SM"+id.ToString("N").ToUpperInvariant();
}

// A separate namespace prevents a proof ID from colliding with avatar/chat/social media.
public sealed class BookingProofStore(IWebHostEnvironment env, IConfiguration config)
{
    readonly string root=Path.GetFullPath(config["BookingPayments:ProofRoot"] ?? Path.Combine(env.ContentRootPath,"App_Data","booking-proofs"));
    string PathFor(Guid id) => Path.Combine(root,id.ToString("N")+".bin");
    public Stream? Open(Guid id) { try { return new FileStream(PathFor(id),FileMode.Open,FileAccess.Read,FileShare.Read); } catch(FileNotFoundException){return null;} catch(DirectoryNotFoundException){return null;} }
    public async Task Save(Guid id, byte[] bytes, CancellationToken ct) {
        Directory.CreateDirectory(root); var temp=Path.Combine(root,".pending-"+Guid.NewGuid().ToString("N"));
        try {
            await File.WriteAllBytesAsync(temp,bytes,ct);
            File.Move(temp,PathFor(id),false);
        } finally { if(File.Exists(temp)) File.Delete(temp); }
    }
}
