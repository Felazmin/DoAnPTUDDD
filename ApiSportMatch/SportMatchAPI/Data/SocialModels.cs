using System.Security.Cryptography;
using System.Text;
using Microsoft.EntityFrameworkCore;
namespace SportMatchAPI.Data;

public sealed class SocialEvent
{
    public Guid Id { get; set; }
    public required string VenueId { get; set; }
    public required string Title { get; set; }
    public required string Description { get; set; }
    public DateTimeOffset Start { get; set; }
    public int Minutes { get; set; }
    public int Capacity { get; set; }
    public int Price { get; set; }
    public bool Active { get; set; }
    public DateTimeOffset CreatedAt { get; set; }
    public DateTimeOffset? CancelledAt { get; set; }
    public Guid? CancellationRequestId { get; set; }
    public string CancelReason { get; set; } = "";
    public required string CreateHash { get; set; }
    public byte[] Revision { get; set; } = [];
}
public sealed class SocialCourt { public Guid EventId { get; set; } public int CourtId { get; set; } public Guid? BlockId { get; set; } }
public sealed class SocialOrder
{
    public Guid Id { get; set; }
    public Guid EventId { get; set; }
    public Guid CustomerId { get; set; }
    public int Quantity { get; set; }
    public int UnitPrice { get; set; }
    public int Total { get; set; }
    public required string EventTitle { get; set; }
    public required string VenueName { get; set; }
    public required string VenueAddress { get; set; }
    public DateTimeOffset Start { get; set; }
    public int Minutes { get; set; }
    public required string ContactName { get; set; }
    public required string ContactPhone { get; set; }
    public string Note { get; set; } = "";
    public DateTimeOffset CreatedAt { get; set; }
    public DateTimeOffset Deadline { get; set; }
    public string PaymentState { get; set; } = "awaiting_proof"; public Guid? DraftProofId { get; set; }
    public Guid? CurrentProofId { get; set; }
    public DateTimeOffset? PaidAt { get; set; }
    public Guid? PaidBy { get; set; }
    public DateTimeOffset? CheckedInAt { get; set; }
    public Guid? CheckedInBy { get; set; }
    public string CancellationState { get; set; } = "none"; public DateTimeOffset? CancelledAt { get; set; }
    public string CancelReason { get; set; } = ""; public string ReviewNote { get; set; } = "";
    public int RefundAmount { get; set; }
    public DateTimeOffset? RefundedAt { get; set; }
    public Guid? RefundedBy { get; set; }
    public string RefundMethod { get; set; } = ""; public string RefundReference { get; set; } = "";
    public required string QrSecret { get; set; }
    public required string CreateHash { get; set; }
    public byte[] Revision { get; set; } = [];
}
public sealed class SocialProof
{
    public Guid Id { get; set; }
    public Guid OrderId { get; set; }
    public required string FileName { get; set; }
    public required string ContentType { get; set; }
    public long Size { get; set; }
    public required string Hash { get; set; }
    public DateTimeOffset CreatedAt { get; set; }
    public DateTimeOffset? SubmittedAt { get; set; }
}
public sealed class SocialAction
{
    public Guid Id { get; set; }
    public Guid OrderId { get; set; }
    public Guid? ActorId { get; set; }
    public required string Kind { get; set; }
    public required string Hash { get; set; }
    public string Note { get; set; } = ""; public DateTimeOffset CreatedAt { get; set; }
}
public static class SocialRules
{
    public static string Rev(byte[] v) => Convert.ToBase64String(v);
    public static string Hash(object input) => Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(System.Text.Json.JsonSerializer.Serialize(input))));
    public static Task Lock(SportMatchDbContext db, Guid id, CancellationToken ct) => db.Database.ExecuteSqlInterpolatedAsync($"DECLARE @r int; EXEC @r=sys.sp_getapplock @Resource={"SportMatch:social:" + id},@LockMode='Exclusive',@LockOwner='Transaction',@LockTimeout=10000; IF @r<0 THROW 51005,'Event busy. Retry.',1;", ct);
    public static DateTimeOffset End(SocialEvent e) => e.Start.AddMinutes(e.Minutes);
    public static DateTimeOffset Deadline(SocialEvent e, DateTimeOffset now) => End(e) < now.AddMinutes(15) ? End(e) : now.AddMinutes(15);
    public static bool Expired(SocialOrder o, DateTimeOffset now) => o.CancelledAt == null && (o.PaymentState == "awaiting_proof" || o.PaymentState == "rejected") && o.Deadline <= now;
    // Caller holds the event transaction lock; expiry and seat allocation are serialized.
    public static async Task Expire(SportMatchDbContext db, Guid eventId, CancellationToken ct)
    {
        var now = DateTimeOffset.UtcNow; var due = await db.SocialOrders.Where(o => o.EventId == eventId && o.CancelledAt == null && (o.PaymentState == "awaiting_proof" || o.PaymentState == "rejected") && o.Deadline <= now).ToListAsync(ct);
        foreach (var o in due) { o.CancelledAt = now; o.CancellationState = "expired"; o.CancelReason = "Hết hạn 15 phút chưa hoàn tất gửi chứng từ; đã trả chỗ."; db.SocialActions.Add(new SocialAction { Id = Guid.NewGuid(), OrderId = o.Id, Kind = "expired", Hash = "", Note = o.CancelReason, CreatedAt = now }); }
        if (due.Count > 0) await db.SaveChangesAsync(ct);
    }
    public static void Configure(ModelBuilder m)
    {
        m.Entity<SocialEvent>(e => { e.HasKey(x => x.Id); e.Property(x => x.VenueId).HasMaxLength(80); e.Property(x => x.Title).HasMaxLength(150); e.Property(x => x.Description).HasMaxLength(2000); e.Property(x => x.CancelReason).HasMaxLength(300); e.Property(x => x.CreateHash).HasMaxLength(64); e.Property(x => x.Revision).IsRowVersion(); e.HasOne<Venue>().WithMany().HasForeignKey(x => x.VenueId).OnDelete(DeleteBehavior.Restrict); e.HasIndex(x => new { x.VenueId, x.Start }); e.ToTable(t => t.HasCheckConstraint("CK_SocialEvent_Values", "[Minutes] BETWEEN 30 AND 240 AND [Minutes]%30=0 AND [Capacity] BETWEEN 2 AND 500 AND [Price] BETWEEN 10000 AND 1000000 AND [Price]%1000=0")); });
        m.Entity<SocialCourt>(e => { e.HasKey(x => new { x.EventId, x.CourtId }); e.HasOne<SocialEvent>().WithMany().HasForeignKey(x => x.EventId).OnDelete(DeleteBehavior.Restrict); e.HasOne<Court>().WithMany().HasForeignKey(x => x.CourtId).OnDelete(DeleteBehavior.Restrict); e.HasOne<CourtBlock>().WithMany().HasForeignKey(x => x.BlockId).OnDelete(DeleteBehavior.Restrict); });
        m.Entity<SocialOrder>(e =>
        {
            e.HasKey(x => x.Id); e.Property(x => x.EventTitle).HasMaxLength(150); e.Property(x => x.VenueName).HasMaxLength(200); e.Property(x => x.VenueAddress).HasMaxLength(400); e.Property(x => x.ContactName).HasMaxLength(60); e.Property(x => x.ContactPhone).HasMaxLength(10); e.Property(x => x.Note).HasMaxLength(300); e.Property(x => x.CancelReason).HasMaxLength(300); e.Property(x => x.ReviewNote).HasMaxLength(300); e.Property(x => x.PaymentState).HasMaxLength(20); e.Property(x => x.CancellationState).HasMaxLength(16); e.Property(x => x.RefundMethod).HasMaxLength(16); e.Property(x => x.RefundReference).HasMaxLength(100); e.Property(x => x.QrSecret).HasMaxLength(64); e.Property(x => x.CreateHash).HasMaxLength(64); e.Property(x => x.Revision).IsRowVersion(); e.HasOne<SocialEvent>().WithMany().HasForeignKey(x => x.EventId).OnDelete(DeleteBehavior.Restrict); e.HasOne<ApiUser>().WithMany().HasForeignKey(x => x.CustomerId).OnDelete(DeleteBehavior.Restrict); e.HasOne<ApiUser>().WithMany().HasForeignKey(x => x.PaidBy).OnDelete(DeleteBehavior.Restrict); e.HasOne<ApiUser>().WithMany().HasForeignKey(x => x.RefundedBy).OnDelete(DeleteBehavior.Restrict); e.HasOne<ApiUser>().WithMany().HasForeignKey(x => x.CheckedInBy).OnDelete(DeleteBehavior.Restrict); e.HasOne<SocialProof>().WithMany().HasForeignKey(x => x.CurrentProofId).OnDelete(DeleteBehavior.Restrict); e.HasOne<SocialProof>().WithMany().HasForeignKey(x => x.DraftProofId).OnDelete(DeleteBehavior.Restrict); e.HasIndex(x => new { x.EventId, x.Deadline }); e.HasIndex(x => new { x.CustomerId, x.CreatedAt });
            e.ToTable(t => { t.HasCheckConstraint("CK_SocialOrder_Values", "[Quantity] BETWEEN 1 AND 2 AND [UnitPrice] BETWEEN 10000 AND 1000000 AND [Total]=CASE WHEN [Quantity]=2 THEN [UnitPrice]*18/10 ELSE [UnitPrice] END AND [RefundAmount] BETWEEN 0 AND [Total]"); t.HasCheckConstraint("CK_SocialOrder_State", "[PaymentState] IN ('awaiting_proof','pending','rejected','paid') AND [CancellationState] IN ('none','requested','rejected','approved','expired') AND (([CancelledAt] IS NULL AND [CancellationState] NOT IN ('approved','expired')) OR ([CancelledAt] IS NOT NULL AND [CancellationState] IN ('approved','expired'))) AND (([PaidAt] IS NULL AND [PaidBy] IS NULL AND [PaymentState]<>'paid') OR ([PaidAt] IS NOT NULL AND [PaidBy] IS NOT NULL AND [PaymentState]='paid')) AND ([CheckedInAt] IS NULL OR ([PaidAt] IS NOT NULL AND [CancelledAt] IS NULL)) AND ([RefundedAt] IS NULL OR ([PaidAt] IS NOT NULL AND [CancelledAt] IS NOT NULL AND [RefundedBy] IS NOT NULL AND [RefundAmount]>0 AND [RefundMethod] IN ('cash','transfer')))"); });
        });
        m.Entity<SocialProof>(e => { e.HasKey(x => x.Id); e.Property(x => x.FileName).HasMaxLength(120); e.Property(x => x.ContentType).HasMaxLength(40); e.Property(x => x.Hash).HasMaxLength(64); e.HasOne<SocialOrder>().WithMany().HasForeignKey(x => x.OrderId).OnDelete(DeleteBehavior.Restrict); e.ToTable(t => t.HasCheckConstraint("CK_SocialProof_Size", "[Size] BETWEEN 1 AND 400000")); });
        m.Entity<SocialAction>(e => { e.HasKey(x => x.Id); e.Property(x => x.Kind).HasMaxLength(20); e.Property(x => x.Hash).HasMaxLength(64); e.Property(x => x.Note).HasMaxLength(300); e.HasOne<SocialOrder>().WithMany().HasForeignKey(x => x.OrderId).OnDelete(DeleteBehavior.Restrict); e.HasOne<ApiUser>().WithMany().HasForeignKey(x => x.ActorId).OnDelete(DeleteBehavior.Restrict); });
    }
}
public sealed class SocialExpiryWorker(IServiceScopeFactory scopes, ILogger<SocialExpiryWorker> logger) : BackgroundService
{
    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        using var timer = new PeriodicTimer(TimeSpan.FromSeconds(30)); do
        {
            try
            {
                await using var scope = scopes.CreateAsyncScope(); var db = scope.ServiceProvider.GetRequiredService<SportMatchDbContext>(); var now = DateTimeOffset.UtcNow;
                var ids = await db.SocialOrders.Where(o => o.CancelledAt == null && (o.PaymentState == "awaiting_proof" || o.PaymentState == "rejected") && o.Deadline <= now).Select(o => o.EventId).Distinct().OrderBy(id => id).Take(100).ToListAsync(stoppingToken);
                foreach (var id in ids) { db.ChangeTracker.Clear(); await using var tx = await db.Database.BeginTransactionAsync(stoppingToken); await SocialRules.Lock(db, id, stoppingToken); await SocialRules.Expire(db, id, stoppingToken); await tx.CommitAsync(stoppingToken); }
            }
            catch (OperationCanceledException) when (stoppingToken.IsCancellationRequested) { return; }
            catch { logger.LogWarning("Chưa xử lý được hạn vé social; sẽ thử lại ở chu kỳ sau."); }
        } while (await timer.WaitForNextTickAsync(stoppingToken));
    }
}
