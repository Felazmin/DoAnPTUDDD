using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using SportMatchAPI.Contracts;
using SportMatchAPI.Data;

namespace SportMatchAPI.Controllers;

public sealed partial class BookingsController
{
    private static DateTimeOffset Start(Booking b) => new(b.Date.ToDateTime(TimeOnly.MinValue).AddHours(b.StartHour), TimeSpan.FromHours(7));
    private static bool CanRequest(Booking b, DateTimeOffset now) => b.CancelledAt is null && b.Attendance=="pending" &&
        b.CancellationState is "none" or "rejected" && Start(b)>now && Start(b)-now>=TimeSpan.FromHours(b.CancelMinimumHours);
    private static int RefundQuote(Booking b,DateTimeOffset now) => b.PaidAt is null?0:(int)((long)b.Total*(Start(b)-now>=TimeSpan.FromHours(b.CancelThresholdHours)?b.CancelEarlyPercent:b.CancelLatePercent)/100);
    private Task<string?> BookingVenue(Guid id, CancellationToken ct) => Visible().Where(b=>b.Id==id)
        .Join(db.Courts,b=>b.CourtId,c=>c.Id,(_,c)=>c.VenueId).SingleOrDefaultAsync(ct);
    private IActionResult Changed() => Conflict(new {message="Lịch hoặc trạng thái xử lý đã thay đổi. Cập nhật lịch trước khi tiếp tục."});

    [HttpPost("{id:guid}/cancellation"), Authorize(Roles="customer")]
    public async Task<IActionResult> RequestCancellation(Guid id, CancellationRequest input, CancellationToken ct)
    {
        if(input.RequestId==Guid.Empty || input.Reason.Trim().Length<5) return BadRequest(new {message="Nhập mã yêu cầu và lý do từ 5 đến 300 ký tự."});
        var venue=await BookingVenue(id,ct);if(venue is null)return NotFound();
        await using var tx=await db.Database.BeginTransactionAsync(ct);await VenueWrites.LockAsync(db,venue,ct);
        var b=await Visible().SingleAsync(b=>b.Id==id,ct);
        if(b.CancellationRequestId==input.RequestId) return b.CancellationReason==input.Reason.Trim()?Ok(await View(b,ct)):Changed();
        if(await db.Set<BookingTransfer>().AnyAsync(p=>p.BookingId==id&&p.State=="pending",ct))return Conflict(new{message="Minh chứng chuyển khoản đang được kiểm tra. Vui lòng chờ kết quả thanh toán hoặc liên hệ chủ sân trước khi yêu cầu hủy."});
        var now=DateTimeOffset.UtcNow;
        if(Convert.ToBase64String(b.Revision)!=input.Revision || !CanRequest(b,now))return Changed();
        var refund=RefundQuote(b,now);
        if(input.ExpectedRefundAmount is int expected && expected!=refund)return Conflict(new {message="Số tiền hoàn dự kiến đã thay đổi theo thời điểm yêu cầu. Tải lại lịch và xác nhận trước khi gửi."});
        b.CancellationState="requested";b.CancellationRequestId=input.RequestId;b.CancellationRequestedAt=now;
        b.CancellationReason=input.Reason.Trim();b.CancellationDecisionId=null;b.CancellationReviewNote="";
        b.CancellationReviewedAt=null;b.CancellationReviewedBy=null;
        b.RefundAmount=refund;
        try {await db.SaveChangesAsync(ct);}catch(DbUpdateConcurrencyException){return Changed();}
        await tx.CommitAsync(ct);return Ok(await View(b,ct));
    }

    [HttpPost("{id:guid}/cancellation/review"), Authorize(Roles="owner")]
    public async Task<IActionResult> ReviewCancellation(Guid id,CancellationDecisionRequest input,CancellationToken ct)
    {
        if(input.RequestId==Guid.Empty || input.Note.Trim().Length<5)return BadRequest(new {message="Nhập mã yêu cầu và ghi chú xử lý từ 5 đến 300 ký tự."});
        var venue=await BookingVenue(id,ct);if(venue is null)return NotFound();
        await using var tx=await db.Database.BeginTransactionAsync(ct);await VenueWrites.LockAsync(db,venue,ct);
        var b=await Visible().SingleAsync(b=>b.Id==id,ct);
        if(b.CancellationDecisionId==input.RequestId)return b.CancellationReviewNote==input.Note.Trim() && (b.CancellationState=="approved")==input.Approve?Ok(await View(b,ct)):Changed();
        if(Convert.ToBase64String(b.Revision)!=input.Revision || b.CancellationState!="requested")return Changed();
        b.CancellationState=input.Approve?"approved":"rejected";b.CancellationDecisionId=input.RequestId;
        b.CancellationReviewNote=input.Note.Trim();b.CancellationReviewedAt=DateTimeOffset.UtcNow;b.CancellationReviewedBy=Actor;
        if(input.Approve){
            var voucher=await db.Set<BookingVoucherUse>().SingleOrDefaultAsync(v=>v.BookingId==id,ct);
            if(voucher is not null){await VoucherRules.Lock(db,voucher.Code,ct);voucher.ReleasedAt??=DateTimeOffset.UtcNow;}
            b.CancelledAt=DateTimeOffset.UtcNow;db.BookingSlots.RemoveRange(await db.BookingSlots.Where(s=>s.BookingId==id).ToListAsync(ct));}
        else {b.RefundAmount=0;}
        try {await db.SaveChangesAsync(ct);}catch(DbUpdateConcurrencyException){return Changed();}
        await tx.CommitAsync(ct);return Ok(await View(b,ct));
    }

    [HttpPost("{id:guid}/refund"), Authorize(Roles="owner,employee")]
    public async Task<IActionResult> RecordRefund(Guid id,RefundRecordRequest input,CancellationToken ct)
    {
        if(input.RequestId==Guid.Empty || input.Reference.Trim().Length<5)return BadRequest(new {message="Nhập mã yêu cầu và thông tin xác nhận đã hoàn tiền."});
        var venue=await BookingVenue(id,ct);if(venue is null)return NotFound();
        await using var tx=await db.Database.BeginTransactionAsync(ct);
        if(IsEmployee)await StaffAccess.LockAsync(db,Actor,ct);
        await VenueWrites.LockAsync(db,venue,ct);
        if(IsEmployee&&!await StaffAccess.Venues(db,Actor,"refund").ContainsAsync(venue,ct))return Forbid();
        var b=await Visible().SingleAsync(b=>b.Id==id,ct);
        if(b.RefundRequestId==input.RequestId)return b.RefundMethod==input.Method && b.RefundReference==input.Reference.Trim()?Ok(await View(b,ct)):Changed();
        if(Convert.ToBase64String(b.Revision)!=input.Revision || b.CancellationState!="approved" || b.PaidAt is null || b.RefundAmount<=0 || b.RefundedAt is not null)return Changed();
        b.RefundRequestId=input.RequestId;b.RefundedAt=DateTimeOffset.UtcNow;b.RefundedBy=Actor;
        b.RefundMethod=input.Method;b.RefundReference=input.Reference.Trim();
        try {await db.SaveChangesAsync(ct);}catch(DbUpdateConcurrencyException){return Changed();}
        await tx.CommitAsync(ct);return Ok(await View(b,ct));
    }
}
