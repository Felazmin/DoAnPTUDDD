using System.ComponentModel.DataAnnotations;
using System.Security.Cryptography;
using System.Text;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using SportMatchAPI.Data;
namespace SportMatchAPI.Controllers;

public sealed record TournamentPurchase(Guid RequestId, Guid EventId, [Range(1, 1)] int Quantity, [Required, StringLength(60, MinimumLength = 2)] string ContactName, [Required, RegularExpression(@"^0[35789]\d{8}$")] string ContactPhone, [Required(AllowEmptyStrings=true), StringLength(300)] string Note, bool Consent, [Range(1, 2000000)] int ExpectedTotal,
    [Required, StringLength(60, MinimumLength=2)] string TeamName,
    [Required, StringLength(60, MinimumLength=2)] string PartnerName,
    [Range(1900,2100)] int BirthYear,
    [Required, StringLength(120), RegularExpression(@"^[^\s@]+@[^\s@]+\.[^\s@]+$")] string Email,
    [Required, RegularExpression(@"^(3\.0|3\.5|4\.0)$")] string SkillLevel, bool AcceptedTerms);
public sealed record TournamentTicketAction(Guid RequestId, [Required, StringLength(64)] string Revision, [Required(AllowEmptyStrings=true), StringLength(300)] string Note = "", bool Approve = false, [Required(AllowEmptyStrings=true), StringLength(180)] string Code = "", [Required(AllowEmptyStrings=true), StringLength(16)] string Method = "", [Required(AllowEmptyStrings=true), StringLength(100)] string Reference = "", Guid? ProofId = null);
public sealed partial class TournamentController
{
    [HttpPost("orders"), Authorize(Roles = "customer")]
    public async Task<IActionResult> Buy(TournamentPurchase r, CancellationToken ct)
    {
        if (r.RequestId == Guid.Empty || r.EventId == Guid.Empty || !r.Consent || !r.AcceptedTerms || r.BirthYear>DateTimeOffset.UtcNow.ToOffset(TimeSpan.FromHours(7)).Year || r.TeamName.Trim().Length<2 || r.PartnerName.Trim().Length<2 || r.ContactName.Trim().Length < 2) return BadRequest(new { message = "Kiểm tra thông tin người mua và xác nhận điều khoản." });
        var hint = await db.TournamentEvents.AsNoTracking().SingleOrDefaultAsync(e => e.Id == r.EventId, ct); if (hint is null) return NotFound();
        await using var tx = await db.Database.BeginTransactionAsync(ct); await Lock(hint, ct); await TournamentRules.Expire(db, hint.Id, ct); await TournamentRules.RequestLock(db,r.RequestId,ct);
        var hash = TournamentRules.Hash(new { r.EventId, r.Quantity, r.TeamName, r.PartnerName, r.BirthYear, r.Email, r.SkillLevel, r.AcceptedTerms, name = r.ContactName.Trim(), r.ContactPhone, note = r.Note.Trim(), r.Consent, r.ExpectedTotal }); var old = await db.TournamentOrders.SingleOrDefaultAsync(o => o.Id == r.RequestId, ct);
        if (old is not null) { if (old.CustomerId != Actor) return NotFound(); return old.CreateHash == hash ? Ok(await OrderView(old, ct)) : Changed("Mã mua vé đã được dùng cho nội dung khác."); }
        var e = await db.TournamentEvents.SingleAsync(e => e.Id == r.EventId, ct); var v = await db.Venues.SingleAsync(v => v.Id == e.VenueId, ct); var now = DateTimeOffset.UtcNow;
        if (!e.Active || e.CancelledAt != null || e.Start <= now || !v.HasPublished || !v.Active || v.AdminSuspended || !await db.Users.AnyAsync(u => u.Id == v.OwnerId && u.Active, ct)) return Changed("Sự kiện không còn nhận mua vé.");
        if (await db.TournamentCourts.AnyAsync(x => x.EventId == e.Id && db.Courts.Any(c => c.Id == x.CourtId && !c.Active), ct)) return Changed("Sân tổ chức đang tạm đóng, chưa nhận vé mới.");
        if (await db.TournamentOrders.AnyAsync(o=>o.EventId==e.Id && o.CustomerId==Actor && o.CancelledAt==null,ct)) return Changed("Bạn đã đăng ký giải đấu này.");
        var total = e.Price; if (total != r.ExpectedTotal) return Changed("Giá vé đã thay đổi. Xem lại tổng tiền trước khi mua.");
        var used = await db.TournamentOrders.Where(o => o.EventId == e.Id && o.CancelledAt == null).SumAsync(o => o.Quantity, ct); if (used + r.Quantity > e.Capacity) return Changed("Không đủ suất đội. Chọn số lượng khác hoặc tải lại.");
        var o = new TournamentOrder { Id = r.RequestId, EventId = e.Id, CustomerId = Actor, TeamName=r.TeamName.Trim(), PartnerName=r.PartnerName.Trim(), BirthYear=r.BirthYear, Email=r.Email.Trim(), SkillLevel=r.SkillLevel, AcceptedTerms=r.AcceptedTerms, Quantity = r.Quantity, UnitPrice = e.Price, Total = total, EventTitle = e.Title, VenueName = v.Name, VenueAddress = v.Address, Start = e.Start, Minutes = e.Minutes, ContactName = r.ContactName.Trim(), ContactPhone = r.ContactPhone, Note = r.Note.Trim(), CreatedAt = now, Deadline = TournamentRules.Deadline(e, now), QrSecret = Convert.ToHexString(RandomNumberGenerator.GetBytes(32)), CreateHash = hash };
        db.TournamentOrders.Add(o); await db.SaveChangesAsync(ct); await tx.CommitAsync(ct); return StatusCode(201, await OrderView(o, ct));
    }
    [HttpPost("orders/{id:guid}/submit-proof"), Authorize(Roles = "customer")]
    public Task<IActionResult> SubmitProof(Guid id, TournamentTicketAction r, CancellationToken ct) => Mutate(id, "submit_proof", r, ct);
    [HttpPost("orders/{id:guid}/payment-review"), Authorize(Roles = "owner,employee")]
    public Task<IActionResult> PaymentReview(Guid id, TournamentTicketAction r, CancellationToken ct) => Mutate(id, "payment_review", r, ct);
    [HttpPost("orders/{id:guid}/cancellation"), Authorize(Roles = "customer")]
    public Task<IActionResult> RequestCancel(Guid id, TournamentTicketAction r, CancellationToken ct) => Mutate(id, "cancel_request", r, ct);
    [HttpPost("orders/{id:guid}/cancellation-review"), Authorize(Roles = "owner")]
    public Task<IActionResult> ReviewCancel(Guid id, TournamentTicketAction r, CancellationToken ct) => Mutate(id, "cancel_review", r, ct);
    [HttpPost("orders/{id:guid}/refund"), Authorize(Roles = "owner,employee")]
    public Task<IActionResult> Refund(Guid id, TournamentTicketAction r, CancellationToken ct) => Mutate(id, "refund", r, ct);
    [HttpPost("orders/{id:guid}/check-in"), Authorize(Roles = "owner,employee")]
    public Task<IActionResult> CheckIn(Guid id, TournamentTicketAction r, CancellationToken ct) => Mutate(id, "check_in", r, ct);
    async Task<IActionResult> Mutate(Guid id, string kind, TournamentTicketAction r, CancellationToken ct)
    {
        if (r.RequestId == Guid.Empty) return BadRequest(); var hint = await Visible().AsNoTracking().SingleOrDefaultAsync(o => o.Id == id, ct); if (hint is null) return NotFound(); var e = await db.TournamentEvents.AsNoTracking().SingleAsync(e => e.Id == hint.EventId, ct);
        await using var tx = await db.Database.BeginTransactionAsync(ct); await Lock(e, ct); await TournamentRules.Expire(db, e.Id, ct); await TournamentRules.RequestLock(db,r.RequestId,ct);
        var o = await Visible().SingleOrDefaultAsync(o => o.Id == id, ct); if (o is null) return NotFound();
        var permission = kind == "payment_review" ? "onsite" : kind == "refund" ? "refund" : kind == "check_in" ? "attendance" : "schedule";
        if (!Customer && !await Can(e.VenueId, permission, ct)) return Forbid();
        var hash = TournamentRules.Hash(r); var replay = await db.TournamentActions.SingleOrDefaultAsync(a => a.Id == r.RequestId, ct); if (replay is not null) { if (replay.OrderId != id || replay.ActorId != Actor) return NotFound(); return replay.Kind == kind && replay.Hash == hash ? Ok(await OrderView(o, ct)) : Changed("Mã thao tác đã dùng cho nội dung khác."); }
        if (TournamentRules.Rev(o.Revision) != r.Revision) return Changed(); var now = DateTimeOffset.UtcNow;
        switch (kind)
        {
            case "submit_proof":
                if (o.CancelledAt != null || now >= o.Deadline || o.CancellationState == "requested" || !(o.PaymentState == "awaiting_proof" || o.PaymentState == "rejected")) return Changed("Vé đã hết hạn hoặc không còn nhận chứng từ.");
                var proof = await db.TournamentProofs.SingleOrDefaultAsync(f => f.Id == r.ProofId && f.OrderId == id && f.SubmittedAt == null, ct); if (proof is null || o.DraftProofId != proof.Id) return BadRequest(new { message = "Tải ảnh chứng từ trước khi bấm hoàn thành." });
                proof.SubmittedAt = now; o.CurrentProofId = proof.Id; o.DraftProofId = null; o.PaymentState = "pending"; break;
            case "payment_review":
                if (r.Note.Trim().Length < 5) return BadRequest(new { message = "Nhập nhận xét ít nhất 5 ký tự." }); if (o.PaymentState != "pending" || o.CurrentProofId == null) return Changed("Chỉ xét chứng từ đã được gửi và đang chờ xác nhận.");
                o.ReviewNote = r.Note.Trim(); if (r.Approve) { o.PaymentState = "paid"; o.PaidAt = now; o.PaidBy = Actor; if (o.CancelledAt != null) o.RefundAmount = o.Total; }
                else { o.PaymentState = "rejected"; o.Deadline = TournamentRules.Deadline(e, now); if (o.CancelledAt == null && o.Deadline <= now) { o.CancelledAt = now; o.CancellationState = "expired"; o.CancelReason = "Giải đấu đã đóng đăng ký, chứng từ không được xác nhận."; } }
                break;
            case "cancel_request":
                if (r.Note.Trim().Length < 5) return BadRequest(new { message = "Nhập lý do hủy ít nhất 5 ký tự." }); if (o.CancelledAt != null || o.CheckedInAt != null || o.CancellationState == "requested" || now > o.Start.AddHours(-24)) return Changed("Chỉ yêu cầu hủy khi còn ít nhất 24 giờ, chưa check-in và chưa có yêu cầu chờ."); o.CancellationState = "requested"; o.CancelReason = r.Note.Trim(); break;
            case "cancel_review":
                if (r.Note.Trim().Length < 5) return BadRequest(new { message = "Nhập nhận xét ít nhất 5 ký tự." }); if (o.CancelledAt != null || o.CheckedInAt != null || o.CancellationState != "requested") return Changed("Yêu cầu hủy không còn hợp lệ."); o.CancellationState = r.Approve ? "approved" : "rejected"; o.ReviewNote = r.Note.Trim(); if (r.Approve) {
                    if(await db.TournamentMatches.AnyAsync(m=>m.EventId==e.Id && (m.First==id || m.Second==id) && (m.State=="completed" || m.State=="scheduled" && m.Start<=now),ct)) return Changed("Đội đã có trận bắt đầu hoặc kết quả.");
                    foreach(var match in await db.TournamentMatches.Where(m=>m.EventId==e.Id && (m.First==id || m.Second==id) && m.State=="scheduled").ToListAsync(ct)) { var before=System.Text.Json.JsonSerializer.Serialize(new {match.Start,match.CourtId,match.State,match.FirstScore,match.SecondScore,match.Note}); match.State="cancelled"; match.Note=r.Note.Trim();
                    db.TournamentMatchActions.Add(new TournamentMatchAction {Id=Guid.NewGuid(),MatchId=match.Id,ActorId=Actor,Kind="auto_cancel",Hash="",Note=match.Note,BeforeJson=before,AfterJson=System.Text.Json.JsonSerializer.Serialize(new {match.Start,match.CourtId,match.State,match.FirstScore,match.SecondScore,match.Note}),CreatedAt=DateTimeOffset.UtcNow}); }
                    o.CancelledAt = now; o.RefundAmount = o.PaidAt is null ? 0 : o.Total; }
                break;
            case "refund":
                if (o.CancelledAt == null || o.PaidAt == null || o.RefundedAt != null || o.RefundAmount <= 0) return Changed("Chưa có khoản hoàn cần ghi nhận hoặc đã ghi nhận trước đó."); if (!(r.Method == "cash" || r.Method == "transfer") || r.Reference.Trim().Length < 5) return BadRequest(new { message = "Chọn tiền mặt/chuyển khoản và nhập mã đối chiếu ít nhất 5 ký tự." }); o.RefundedAt = now; o.RefundedBy = Actor; o.RefundMethod = r.Method; o.RefundReference = r.Reference.Trim(); break;
            case "check_in":
                if (o.CancelledAt != null || o.PaidAt == null || o.CheckedInAt != null || o.CancellationState == "requested" || now < o.Start.AddMinutes(-30) || now >= o.Start.AddMinutes(o.Minutes)) return Changed("Chỉ check-in vé đã xác nhận tiền, từ 30 phút trước đến trước giờ kết thúc, không đang chờ hủy.");
                var expected = Encoding.UTF8.GetBytes($"SM-TOUR:{o.Id}:{o.QrSecret}"); var supplied = Encoding.UTF8.GetBytes(r.Code); if (!CryptographicOperations.FixedTimeEquals(expected, supplied)) return BadRequest(new { message = "Mã QR không khớp vé." }); o.CheckedInAt = now; o.CheckedInBy = Actor; break;
        }
        db.TournamentActions.Add(new TournamentAction { Id = r.RequestId, OrderId = id, ActorId = Actor, Kind = kind, Hash = hash, Note = r.Note.Trim(), CreatedAt = now }); await db.SaveChangesAsync(ct); await tx.CommitAsync(ct); return Ok(await OrderView(o, ct));
    }
}
