using System.ComponentModel.DataAnnotations;
using System.Text.RegularExpressions;
using Microsoft.EntityFrameworkCore;
namespace SportMatchAPI.Data;

public sealed class BookingVoucherCampaign
{
    public Guid Id {get;set;}
    public Guid IssuerId {get;set;}
    public Guid? OwnerId {get;set;}
    public string Code {get;set;}="";
    public string Title {get;set;}="";
    public string? VenueId {get;set;}
    public string Sport {get;set;}="";
    public string Kind {get;set;}="percent";
    public int Value {get;set;}
    public int MaxDiscount {get;set;}
    public int Minimum {get;set;}
    public DateOnly FromDate {get;set;}
    public DateOnly ToDate {get;set;}
    public int TotalLimit {get;set;}
    public int PerCustomerLimit {get;set;}
    public bool Active {get;set;}
    public DateTimeOffset CreatedAt {get;set;}
    public DateTimeOffset UpdatedAt {get;set;}
    public Guid UpdatedBy {get;set;}
    public string CreateHash {get;set;}="";
    public Guid LastRequestId {get;set;}
    public string LastRequestHash {get;set;}="";
    public byte[] Revision {get;set;}=[];
}
public sealed class BookingVoucherUse
{
    public Guid BookingId {get;set;}
    public Guid CampaignId {get;set;}
    public Guid CustomerId {get;set;}
    public string Code {get;set;}="";
    public string Title {get;set;}="";
    public string CampaignRevision {get;set;}="";
    public int Subtotal {get;set;}
    public int Discount {get;set;}
    public DateTimeOffset CreatedAt {get;set;}
    public DateTimeOffset? ReleasedAt {get;set;}
}
public sealed record VoucherSaveRequest(Guid RequestId,
    [Required,StringLength(30,MinimumLength=3)]string Code,
    [Required,StringLength(120,MinimumLength=3)]string Title,
    [StringLength(80)]string? VenueId,[StringLength(40)]string Sport,
    [Required,RegularExpression("^(percent|amount)$")]string Kind,
    [Range(1,1000000)]int Value,[Range(0,10000000)]int MaxDiscount,
    [Range(0,10000000)]int Minimum,DateOnly FromDate,DateOnly ToDate,
    [Range(1,1000000)]int TotalLimit,[Range(1,10000)]int PerCustomerLimit,
    bool Active,[StringLength(64)]string Revision="");
public sealed record VoucherQuoteRequest([Required,StringLength(30)]string Code,
    [Range(1,int.MaxValue)]int CourtId,DateOnly Date,
    [Range(0,23)]int StartHour,[Range(1,4)]int Hours);

public static class VoucherRules
{
    public static string Normalize(string? code)=>(code??"").Trim().ToUpperInvariant();
    public static string Rev(byte[] value)=>Convert.ToBase64String(value);
    public static DateOnly Today=>DateOnly.FromDateTime(DateTimeOffset.UtcNow.ToOffset(TimeSpan.FromHours(7)).DateTime);
    public static Task Lock(SportMatchDbContext db,string code,CancellationToken ct)=>db.Database.ExecuteSqlInterpolatedAsync($"DECLARE @r int; EXEC @r=sys.sp_getapplock @Resource={"SportMatch:voucher:"+code},@LockMode='Exclusive',@LockOwner='Transaction',@LockTimeout=10000; IF @r<0 THROW 51014,'Voucher busy.',1;",ct);
    public static string? Invalid(VoucherSaveRequest r) {
        if(r.RequestId==Guid.Empty||!Regex.IsMatch(Normalize(r.Code),"^[A-Z0-9_-]{3,30}$")||r.Title.Trim().Length<3)return "Mã gồm 3–30 chữ cái không dấu, chữ số, dấu gạch ngang hoặc gạch dưới; nhập tên ưu đãi.";
        if(r.ToDate<r.FromDate||r.FromDate.Year<2000||r.ToDate.Year>2100)return "Khoảng ngày áp dụng không hợp lệ.";
        if(r.PerCustomerLimit>r.TotalLimit)return "Lượt tối đa mỗi khách không được vượt tổng lượt.";
        if(r.Kind=="percent"&&(r.Value>90||r.MaxDiscount<1))return "Giảm theo phần trăm từ 1–90% và cần mức giảm tối đa.";
        if(r.Kind=="amount"&&r.Minimum<r.Value+1000)return "Ưu đãi cố định cần đơn tối thiểu lớn hơn mức giảm ít nhất 1.000đ.";
        return null;
    }
    public static int Discount(BookingVoucherCampaign v,int subtotal)=>v.Kind=="percent"?(int)Math.Min((long)subtotal*v.Value/100,v.MaxDiscount):v.Value;
    public static async Task<string?> Unavailable(SportMatchDbContext db,BookingVoucherCampaign? v,Guid customer,Venue venue,int subtotal,CancellationToken ct) {
        if(v is null||!v.Active)return "Mã không tồn tại hoặc đã tạm ngưng.";
        if(Today<v.FromDate||Today>v.ToDate)return "Mã chưa đến ngày áp dụng hoặc đã hết hạn.";
        if(!await db.Users.AnyAsync(u=>u.Id==v.IssuerId&&u.Active,ct))return "Đơn vị phát hành mã đã ngừng hoạt động.";
        if(v.OwnerId is Guid owner&&owner!=venue.OwnerId||v.VenueId is not null&&v.VenueId!=venue.Id||v.Sport.Length>0&&v.Sport!=venue.Sport)return "Mã không áp dụng cho cơ sở hoặc môn thể thao này.";
        if(subtotal<v.Minimum)return $"Đơn tối thiểu {v.Minimum:N0}đ để dùng mã này.";
        var used=db.Set<BookingVoucherUse>().Where(u=>u.CampaignId==v.Id&&u.ReleasedAt==null);
        if(await used.CountAsync(ct)>=v.TotalLimit)return "Mã đã hết tổng lượt sử dụng.";
        if(await used.CountAsync(u=>u.CustomerId==customer,ct)>=v.PerCustomerLimit)return "Bạn đã dùng hết lượt của mã này.";
        if(Discount(v,subtotal)<=0||Discount(v,subtotal)>=subtotal)return "Mức giảm không hợp lệ với tiền sân hiện tại.";
        return null;
    }
    public static void Configure(ModelBuilder m) {
        m.Entity<BookingVoucherCampaign>(e=>{
            e.HasKey(x=>x.Id);e.HasIndex(x=>x.Code).IsUnique();e.Property(x=>x.Code).HasMaxLength(30);e.Property(x=>x.Title).HasMaxLength(120);
            e.Property(x=>x.VenueId).HasMaxLength(80);e.Property(x=>x.Sport).HasMaxLength(40);e.Property(x=>x.Kind).HasMaxLength(10);
            e.Property(x=>x.CreateHash).HasMaxLength(64);e.Property(x=>x.LastRequestHash).HasMaxLength(64);e.Property(x=>x.Revision).IsRowVersion();
            e.HasOne<ApiUser>().WithMany().HasForeignKey(x=>x.IssuerId).OnDelete(DeleteBehavior.Restrict);
            e.HasOne<ApiUser>().WithMany().HasForeignKey(x=>x.OwnerId).OnDelete(DeleteBehavior.Restrict);
            e.HasOne<Venue>().WithMany().HasForeignKey(x=>x.VenueId).OnDelete(DeleteBehavior.Restrict);
            e.ToTable(t=>t.HasCheckConstraint("CK_Voucher_Rules","[TotalLimit]>0 AND [PerCustomerLimit]>0 AND [PerCustomerLimit]<=[TotalLimit] AND [Minimum]>=0 AND [ToDate]>=[FromDate] AND (([Kind]='percent' AND [Value] BETWEEN 1 AND 90 AND [MaxDiscount]>0) OR ([Kind]='amount' AND [Value]>0 AND [Minimum]>=[Value]+1000))"));
        });
        m.Entity<BookingVoucherUse>(e=>{
            e.HasKey(x=>x.BookingId);e.Property(x=>x.Code).HasMaxLength(30);e.Property(x=>x.Title).HasMaxLength(120);e.Property(x=>x.CampaignRevision).HasMaxLength(64);
            e.HasIndex(x=>new{x.CampaignId,x.CustomerId,x.ReleasedAt});
            e.HasOne<Booking>().WithOne().HasForeignKey<BookingVoucherUse>(x=>x.BookingId).OnDelete(DeleteBehavior.Restrict);
            e.HasOne<BookingVoucherCampaign>().WithMany().HasForeignKey(x=>x.CampaignId).OnDelete(DeleteBehavior.Restrict);
            e.HasOne<ApiUser>().WithMany().HasForeignKey(x=>x.CustomerId).OnDelete(DeleteBehavior.Restrict);
            e.ToTable(t=>t.HasCheckConstraint("CK_VoucherUse_Money","[Discount]>0 AND [Subtotal]>[Discount]"));
        });
    }
}
