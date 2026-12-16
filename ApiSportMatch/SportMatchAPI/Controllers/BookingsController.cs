using System.Security.Claims;
using System.Text.Json;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;
using SportMatchAPI.Contracts;
using SportMatchAPI.Data;

namespace SportMatchAPI.Controllers;

[ApiController, Route("api/bookings"), Authorize]
public sealed partial class BookingsController(SportMatchDbContext db) : ControllerBase
{
    private Guid Actor => Guid.Parse(User.FindFirstValue(ClaimTypes.NameIdentifier)!);
    private bool IsEmployee => User.IsInRole("employee");
    private bool IsOwner => User.IsInRole("owner");

    private IQueryable<Booking> Visible() => IsOwner
        ? db.Bookings.Where(b => db.Courts.Any(c => c.Id == b.CourtId &&
            db.Venues.Any(v => v.Id == c.VenueId && v.OwnerId == Actor)))
        : IsEmployee ? db.Bookings.Where(b=>db.Courts.Any(c=>c.Id==b.CourtId&&StaffAccess.Venues(db,Actor,"schedule").Contains(c.VenueId))) : db.Bookings.Where(b => b.CustomerId == Actor);

    private async Task<object> View(Booking b, CancellationToken ct) {
        var court = await db.Courts.AsNoTracking().SingleAsync(c => c.Id == b.CourtId, ct);
        var venue = await db.Venues.AsNoTracking().SingleAsync(v => v.Id == court.VenueId, ct);
        var transfer=await db.Set<BookingTransfer>().AsNoTracking().SingleOrDefaultAsync(p=>p.BookingId==b.Id,ct);
        var privatePayment=User.IsInRole("customer")||IsOwner||IsEmployee&&await StaffAccess.Venues(db,Actor,"onsite").ContainsAsync(venue.Id,ct);
        var proofs=privatePayment&&transfer is not null ? await db.Set<BookingProof>().AsNoTracking().Where(f=>f.BookingId==b.Id).OrderByDescending(f=>f.CreatedAt).Select(f=>new{f.Id,f.FileName,f.ContentType,f.Size,f.CreatedAt}).ToArrayAsync(ct):[];
        var voucher=await db.Set<BookingVoucherUse>().AsNoTracking().SingleOrDefaultAsync(x=>x.BookingId==b.Id,ct);
        return new {
        subtotal=voucher?.Subtotal??b.Total,discount=voucher?.Discount??0,voucherCode=voucher?.Code,voucherTitle=voucher?.Title,
        paymentMethod=transfer is null?"onsite":"transfer",
        paymentState=transfer?.State ?? (b.PaidAt.HasValue?"paid":"unpaid"),
        payment=transfer is null?null:new {
            transfer.State,transfer.ReviewNote,transfer.CurrentProofId,
            reference=BookingPaymentModels.Reference(b.Id),
            bankAccount=privatePayment?new{transfer.Bank,transfer.Holder,transfer.Account}:null,
            proofs,
            canUpload=User.IsInRole("customer")&&BookingPaymentModels.Open(b)&&transfer.State is "awaiting_proof" or "rejected",
            canReview=privatePayment&&!User.IsInRole("customer")&&BookingPaymentModels.Open(b)&&transfer.State=="pending",
        },
        b.Id, b.CourtId, b.Date, b.StartHour, b.Hours, b.HourlyPrice, b.Total,
        b.ContactName, b.ContactPhone, b.CreatedAt, b.PaidAt, b.Attendance, b.AttendanceAt,
        status = b.CancelledAt.HasValue ? "cancelled" : transfer is not null ? transfer.State : b.PaidAt.HasValue ? "paid_at_venue" : "unpaid_at_venue",
        paid = b.PaidAt.HasValue,
        cancellationPolicy = new { thresholdHours=b.CancelThresholdHours, minimumHours=b.CancelMinimumHours, earlyPercent=b.CancelEarlyPercent, latePercent=b.CancelLatePercent },
        canRequestCancellation = CanRequest(b, DateTimeOffset.UtcNow) && transfer?.State!="pending",
        estimatedRefundAmount = CanRequest(b,DateTimeOffset.UtcNow) ? RefundQuote(b,DateTimeOffset.UtcNow) : 0,
        cancellationStatus=b.CancellationState, b.CancellationReason, b.CancellationRequestedAt,
        b.CancellationReviewNote, b.CancellationReviewedAt, b.CancelledAt, b.RefundAmount,
        refundStatus = b.RefundedAt.HasValue ? "completed" : b.CancelledAt.HasValue && b.RefundAmount > 0 ? "pending" : "none",
        b.RefundedAt, b.RefundMethod, b.RefundReference,
        revision = Convert.ToBase64String(b.Revision),
        venueId = venue.Id, venueName = venue.Name, venueAddress = venue.Address, sport = venue.Sport, courtName = court.Name,
        hourlyRates = JsonSerializer.Deserialize<int[]>(b.HourlyRatesJson),
    };
    }

    [HttpGet]
    public async Task<IActionResult> List(CancellationToken ct)
    {
        // A bounded list avoids loading every order in a growing database.
        var rows = await Visible().AsNoTracking().OrderByDescending(b => b.Date)
            .ThenByDescending(b => b.StartHour).ThenBy(b => b.Id).Take(100).ToListAsync(ct);
        var result = new List<object>();
        foreach (var b in rows) result.Add(await View(b, ct));
        return Ok(result);
    }

    [HttpGet("{id:guid}")]
    public async Task<IActionResult> Get(Guid id, CancellationToken ct)
    {
        var booking = await Visible().AsNoTracking().SingleOrDefaultAsync(b => b.Id == id, ct);
        return booking is null ? NotFound() : Ok(await View(booking, ct));
    }

    [HttpPost, Authorize(Roles = "customer")]
    public async Task<IActionResult> Create(BookingRequest input, CancellationToken ct)
    {
        if (input.RequestId == Guid.Empty || input.ContactName.Trim().Length < 2)
            return BadRequest(new { message = "Kiểm tra mã yêu cầu và họ tên." });
        var existing = await db.Bookings.AsNoTracking().SingleOrDefaultAsync(
            b => b.CustomerId == Actor && b.RequestId == input.RequestId, ct);
        if (existing is not null) return await Replay(existing, input, ct);
        var venueId = await db.Courts.Where(c => c.Id == input.CourtId).Select(c => c.VenueId).SingleOrDefaultAsync(ct);
        if (venueId is null) return NotFound();
        await using var tx = await db.Database.BeginTransactionAsync(ct);
        await VenueWrites.LockAsync(db, venueId, ct);
        existing = await db.Bookings.AsNoTracking().SingleOrDefaultAsync(b => b.CustomerId == Actor && b.RequestId == input.RequestId, ct);
        if (existing is not null) return await Replay(existing, input, ct);
        var court = await db.Courts.AsNoTracking().SingleOrDefaultAsync(c => c.Id == input.CourtId && c.Active, ct);
        if (court is null) return NotFound();
        var venue = await db.Venues.AsNoTracking().SingleAsync(v => v.Id == court.VenueId, ct);
        if (!venue.Active || !venue.HasPublished || venue.AdminSuspended || !await db.Users.AnyAsync(u=>u.Id==venue.OwnerId && u.Active,ct)) return Conflict(new { message = "Cơ sở đang tạm ngừng nhận lịch mới." });
        if(input.ExpectedCancellationPolicy is { } p &&
            (p.ThresholdHours!=venue.CancelThresholdHours || p.MinimumHours!=venue.CancelMinimumHours || p.EarlyPercent!=venue.CancelEarlyPercent || p.LatePercent!=venue.CancelLatePercent))
            return Conflict(new {message="Chính sách hủy đã thay đổi. Tải lại lịch và xác nhận chính sách mới trước khi đặt."});
        var now = DateTimeOffset.UtcNow.ToOffset(TimeSpan.FromHours(7));
        var today = DateOnly.FromDateTime(now.DateTime);
        if (input.Date < today || input.Date > today.AddDays(30) ||
            input.StartHour < venue.OpenHour || input.StartHour + input.Hours > venue.CloseHour ||
            input.Date.ToDateTime(new TimeOnly(input.StartHour, 0)) <= now.DateTime)
            return BadRequest(new { message = "Giờ chơi phải còn ở tương lai và trong giờ mở cửa, tối đa 30 ngày tới." });
        var bands = await db.PriceBands.AsNoTracking().Where(b => b.CourtId == court.Id).ToListAsync(ct);
        var rates = Enumerable.Range(input.StartHour, input.Hours).Select(h => VenueWrites.Rate(court, bands, input.Date, h)).ToArray();
        if (input.ExpectedHourlyPrice != rates[0] ||
            (input.ExpectedHourlyRates is not null ? !input.ExpectedHourlyRates.SequenceEqual(rates) : rates.Any(r => r != input.ExpectedHourlyPrice)))
            return Conflict(new { message = "Giá đã thay đổi. Tải lại lịch trước khi đặt." });
        if (await db.CourtBlocks.AnyAsync(b => b.CourtId == court.Id && b.Date == input.Date && b.StartHour < input.StartHour + input.Hours && input.StartHour < b.StartHour + b.Hours, ct))
            return Conflict(new { message = "Khung giờ đã bị khóa. Vui lòng chọn giờ khác." });
        BookingVoucherCampaign? campaign=null;var discount=0;
        var voucherCode=VoucherRules.Normalize(input.VoucherCode);
        if(voucherCode.Length>0) {
            await VoucherRules.Lock(db,voucherCode,ct);
            campaign=await db.Set<BookingVoucherCampaign>().AsNoTracking().SingleOrDefaultAsync(v=>v.Code==voucherCode,ct);
            var unavailable=await VoucherRules.Unavailable(db,campaign,Actor,venue,rates.Sum(),ct);
            if(unavailable is not null)return Conflict(new{message=unavailable,code="voucher_unavailable"});
            discount=VoucherRules.Discount(campaign!,rates.Sum());
            if(input.ExpectedDiscount!=discount||input.ExpectedVoucherRevision!=VoucherRules.Rev(campaign!.Revision))
                return Conflict(new{message="Điều kiện hoặc số tiền ưu đãi đã thay đổi. Chọn lại mã để xác nhận.",code="voucher_unavailable"});
        } else if(input.ExpectedDiscount is >0)return BadRequest(new{message="Cần chọn mã hợp lệ trước khi giảm giá."});
        OwnerBankAccount? bank=null;
        if(input.PaymentMethod=="transfer") {
            await BookingPaymentModels.BankLock(db,venue.OwnerId,ct);
            bank=await db.Set<OwnerBankAccount>().AsNoTracking().SingleOrDefaultAsync(a=>a.OwnerId==venue.OwnerId&&a.Enabled,ct);
            if(bank is null||Convert.ToBase64String(bank.Revision)!=input.ExpectedBankRevision)
                return Conflict(new{message="Thông tin ngân hàng đã thay đổi hoặc chuyển khoản chưa được mở. Tải lại phương thức thanh toán."});
        }
        var booking = new Booking {
            Id = Guid.NewGuid(), CustomerId = Actor, RequestId = input.RequestId,
            CourtId = court.Id, Date = input.Date, StartHour = input.StartHour,
            Hours = input.Hours, HourlyPrice = rates[0], HourlyRatesJson = JsonSerializer.Serialize(rates),
            Total = rates.Sum()-discount,
            ContactName = input.ContactName.Trim(), ContactPhone = input.ContactPhone,
            CreatedAt = DateTimeOffset.UtcNow,
            CancelThresholdHours=venue.CancelThresholdHours, CancelMinimumHours=venue.CancelMinimumHours,
            CancelEarlyPercent=venue.CancelEarlyPercent, CancelLatePercent=venue.CancelLatePercent,
        };
        db.Bookings.Add(booking);
        if(campaign is not null)db.Add(new BookingVoucherUse{BookingId=booking.Id,CampaignId=campaign.Id,CustomerId=Actor,Code=campaign.Code,Title=campaign.Title,CampaignRevision=VoucherRules.Rev(campaign.Revision),Subtotal=rates.Sum(),Discount=discount,CreatedAt=DateTimeOffset.UtcNow});
        if(bank is not null)db.Add(new BookingTransfer{BookingId=booking.Id,Bank=bank.Bank,Holder=bank.Holder,Account=bank.Account,BankRevision=Convert.ToBase64String(bank.Revision)});
        for (var hour = input.StartHour; hour < input.StartHour + input.Hours; hour++)
            db.BookingSlots.Add(new BookingSlot { CourtId = court.Id, Date = input.Date, Hour = hour, BookingId = booking.Id });
        try
        {
            // EF commits the order and every slot in one transaction. The slot PK arbitrates races.
            await db.SaveChangesAsync(ct);
            await tx.CommitAsync(ct);
        }
        catch (DbUpdateException ex) when (ex.InnerException is SqlException { Number: 2601 or 2627 })
        {
            await tx.RollbackAsync(ct);
            await tx.DisposeAsync();
            db.ChangeTracker.Clear();
            existing = await db.Bookings.AsNoTracking().SingleOrDefaultAsync(
                b => b.CustomerId == Actor && b.RequestId == input.RequestId, ct);
            return existing is null
                ? Conflict(new { message = "Khung giờ vừa được đặt. Chọn giờ khác." })
                : await Replay(existing, input, ct);
        }
        return CreatedAtAction(nameof(Get), new { id = booking.Id }, await View(booking, ct));
    }

    private async Task<IActionResult> Replay(Booking booking, BookingRequest input, CancellationToken ct) =>
        (await db.Set<BookingVoucherUse>().Where(v=>v.BookingId==booking.Id).Select(v=>v.Code).SingleOrDefaultAsync(ct)??"")==VoucherRules.Normalize(input.VoucherCode) &&
        (VoucherRules.Normalize(input.VoucherCode).Length==0 || await db.Set<BookingVoucherUse>().AnyAsync(v=>v.BookingId==booking.Id&&v.Discount==input.ExpectedDiscount&&v.CampaignRevision==input.ExpectedVoucherRevision,ct)) &&
        (await db.Set<BookingTransfer>().AnyAsync(p=>p.BookingId==booking.Id,ct)?"transfer":"onsite")==input.PaymentMethod &&
        (input.PaymentMethod!="transfer" || await db.Set<BookingTransfer>().AnyAsync(p=>p.BookingId==booking.Id&&p.BankRevision==input.ExpectedBankRevision,ct)) &&
        booking.CourtId == input.CourtId && booking.Date == input.Date &&
        booking.StartHour == input.StartHour && booking.Hours == input.Hours &&
        booking.ContactName == input.ContactName.Trim() && booking.ContactPhone == input.ContactPhone &&
        booking.HourlyPrice == input.ExpectedHourlyPrice &&
        (input.ExpectedCancellationPolicy is null ||
            (input.ExpectedCancellationPolicy.ThresholdHours==booking.CancelThresholdHours && input.ExpectedCancellationPolicy.MinimumHours==booking.CancelMinimumHours && input.ExpectedCancellationPolicy.EarlyPercent==booking.CancelEarlyPercent && input.ExpectedCancellationPolicy.LatePercent==booking.CancelLatePercent)) &&
        (input.ExpectedHourlyRates is null || input.ExpectedHourlyRates.SequenceEqual(JsonSerializer.Deserialize<int[]>(booking.HourlyRatesJson) ?? []))
            ? Ok(await View(booking, ct))
            : Conflict(new { message = "Mã yêu cầu đã được dùng cho nội dung khác." });

    [HttpPost("{id:guid}/onsite-payment"), Authorize(Roles = "owner,employee")]
    public async Task<IActionResult> RecordReceipt(Guid id, ReceiptRequest input, CancellationToken ct)
    {
        var venue=await BookingVenue(id,ct);if(venue is null)return NotFound();
        await using var tx=await db.Database.BeginTransactionAsync(ct);
        if(IsEmployee)await StaffAccess.LockAsync(db,Actor,ct);
        await VenueWrites.LockAsync(db,venue,ct);
        if(IsEmployee&&!await StaffAccess.Venues(db,Actor,"onsite").ContainsAsync(venue,ct))return Forbid();
        var booking = await Visible().SingleOrDefaultAsync(b => b.Id == id, ct);
        if (booking is null) return NotFound();
        var now = DateTimeOffset.UtcNow;
        var end = new DateTimeOffset(booking.Date.ToDateTime(TimeOnly.MinValue)
            .AddHours(booking.StartHour + booking.Hours), TimeSpan.FromHours(7));
        if (await db.Set<BookingTransfer>().AnyAsync(p=>p.BookingId==id,ct) || booking.PaidAt is not null || booking.CancellationState is "requested" or "approved" || now >= end ||
            input.Revision != Convert.ToBase64String(booking.Revision))
            return Conflict(new { message = "Đơn đã thay đổi, đã thu hoặc đã hết giờ. Tải lại trước khi xác nhận." });
        booking.PaidAt = now;
        booking.PaidBy = Actor;
        try { await db.SaveChangesAsync(ct); }
        catch (DbUpdateConcurrencyException) {
            return Conflict(new { message = "Đơn đã được xử lý ở thiết bị khác. Tải lại danh sách." });
        }
        await tx.CommitAsync(ct);
        return Ok(await View(booking, ct));
    }
}
