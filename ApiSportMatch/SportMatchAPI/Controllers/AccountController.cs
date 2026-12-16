using System.Security.Claims;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;
using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;
using SportMatchAPI.Contracts;
using SportMatchAPI.Data;
namespace SportMatchAPI.Controllers;

[ApiController, Route("api/auth"), EnableRateLimiting("account")]
public sealed class AccountController(SportMatchDbContext db, IPasswordHasher<ApiUser> hasher) : ControllerBase
{
    Guid Actor => Guid.Parse(User.FindFirstValue(ClaimTypes.NameIdentifier)!);
    bool Verify(ApiUser u, string password) { if(u.PasswordHash.Length==0)return false; try{return hasher.VerifyHashedPassword(u,u.PasswordHash,password)!=PasswordVerificationResult.Failed;}catch(FormatException){return false;} }
    async Task<object> Profile(ApiUser u, CancellationToken ct)
    {
        var staff = await db.StaffProfiles.AsNoTracking().SingleOrDefaultAsync(s => s.UserId == u.Id, ct);
        return new
        {
            u.Id,
            u.Identifier,
            u.DisplayName,
            u.Role,
            u.Phone,
            u.Email,
            u.BirthYear,u.AvatarFileId,
            u.RegisteredAt,
            revision = Convert.ToBase64String(u.Revision),
            recoveryConfigured = u.RecoveryHash.Length > 0,
            contactVerified = false,
            hasLocalPassword = u.PasswordHash.Length>0,
            permissions = staff is null ? Array.Empty<string>() : StaffAccess.Granted(staff),
            venueIds = staff is null ? Array.Empty<string>() : await db.StaffVenues.Where(v => v.UserId == u.Id).Select(v => v.VenueId).ToArrayAsync(ct)
        };
    }
    bool CurrentSession(ApiUser u) => u.SecurityVersion == int.Parse(User.FindFirstValue("auth_version") ?? "0");
    IActionResult Changed() => Conflict(new { message = "Hồ sơ đã thay đổi. Tải lại thông tin trước khi lưu." });
    async Task<bool> IdentityUsed(string value, Guid except, CancellationToken ct) => await db.Users.AnyAsync(u => u.Id != except && (u.Identifier == value || u.Phone == value || u.Email == value), ct) || await db.Set<FirebaseIdentity>().AnyAsync(l=>l.UserId!=except&&l.VerifiedEmail==value,ct);
    [HttpPost("register"), AllowAnonymous]
    public async Task<IActionResult> Register(RegisterAccountRequest input, CancellationToken ct)
    {
        var id = AccountIdentity.Normalize(input.Identifier); var code = AccountIdentity.CodeHash(input.RecoveryCode);
        if (input.RequestId == Guid.Empty || !input.Consent || input.Name.Trim().Length < 2 ||
            !(AccountIdentity.IsPhone(id) || AccountIdentity.IsEmail(id)) || !AccountIdentity.Password(input.Password) || code.Length == 0)
            return BadRequest(new { message = "Kiểm tra họ tên, email/số điện thoại, đồng ý điều khoản và mật khẩu 8–128 ký tự gồm chữ và số." });
        await using var tx = await db.Database.BeginTransactionAsync(ct); await AccountIdentity.LockIdentities(db, ct);
        var existing = await db.Users.SingleOrDefaultAsync(u => u.Id == input.RequestId, ct);
        if (existing is not null) return existing.Active && existing.Role == "customer" && existing.Identifier == id && existing.DisplayName == input.Name.Trim() &&
            AccountIdentity.Matches(existing.RecoveryHash, code) && Verify(existing, input.Password) ? Ok(await Profile(existing, ct)) :
            Conflict(new { message = "Mã đăng ký đã được dùng cho nội dung khác." });
        if (await IdentityUsed(id, Guid.Empty, ct)) return Conflict(new { message = "Email hoặc số điện thoại đã được sử dụng." });
        var u = new ApiUser
        {
            Id = input.RequestId,
            Identifier = id,
            Phone = AccountIdentity.IsPhone(id) ? id : null,
            Email = AccountIdentity.IsEmail(id) ? id : null,
            DisplayName = input.Name.Trim(),
            Role = "customer",
            Active = true,
            PasswordHash = "",
            RecoveryHash = code,
            RegisteredAt = DateTimeOffset.UtcNow
        };
        u.PasswordHash = hasher.HashPassword(u, input.Password); db.Users.Add(u);
        try { await db.SaveChangesAsync(ct); } catch (DbUpdateException ex) when (ex.InnerException is SqlException { Number: 2601 or 2627 }) { return Conflict(new { message = "Email hoặc số điện thoại vừa được đăng ký. Vui lòng đăng nhập." }); }
        await tx.CommitAsync(ct); return StatusCode(201, await Profile(u, ct));
    }
    [HttpPut("profile"), Authorize(Roles = "customer,owner,admin")]
    public async Task<IActionResult> UpdateProfile(ProfileRequest input, CancellationToken ct)
    {
        var phone = string.IsNullOrWhiteSpace(input.Phone) ? null : AccountIdentity.Normalize(input.Phone);
        var email = string.IsNullOrWhiteSpace(input.Email) ? null : AccountIdentity.Normalize(input.Email);
        if (input.Name.Trim().Length < 2 || phone is not null && !AccountIdentity.IsPhone(phone) || email is not null && !AccountIdentity.IsEmail(email) || input.BirthYear > DateTimeOffset.UtcNow.ToOffset(TimeSpan.FromHours(7)).Year)
            return BadRequest(new { message = "Kiểm tra họ tên, số điện thoại, email và năm sinh." });
        await using var tx = await db.Database.BeginTransactionAsync(ct); await AccountIdentity.LockIdentities(db, ct); await StaffAccess.LockAsync(db, Actor, ct);
        var u = await db.Users.SingleAsync(u => u.Id == Actor, ct);
        if (!CurrentSession(u)) return Unauthorized();
        if (input.Revision != Convert.ToBase64String(u.Revision)) return Changed();
        if (phone is not null && await IdentityUsed(phone, Actor, ct) || email is not null && await IdentityUsed(email, Actor, ct)) return Conflict(new { message = "Thông tin liên hệ đã được tài khoản khác sử dụng." });
        u.DisplayName = input.Name.Trim(); u.Phone = phone; u.Email = email; u.BirthYear = input.BirthYear;
        try { await db.SaveChangesAsync(ct); }
        catch (DbUpdateConcurrencyException) { return Changed(); }
        catch (DbUpdateException ex) when (ex.InnerException is SqlException { Number: 2601 or 2627 }) { return Conflict(new { message = "Thông tin liên hệ vừa được sử dụng. Tải lại trước khi sửa." }); }
        await tx.CommitAsync(ct); return Ok(await Profile(u, ct));
    }
    [HttpPost("change-password"), Authorize]
    public async Task<IActionResult> ChangePassword(PasswordRequest input, CancellationToken ct)
    {
        if (!AccountIdentity.Password(input.NewPassword) || input.NewPassword == input.CurrentPassword) return BadRequest(new { message = "Mật khẩu mới phải khác mật khẩu cũ, từ 8–128 ký tự gồm chữ và số." });
        await using var tx = await db.Database.BeginTransactionAsync(ct); await StaffAccess.LockAsync(db, Actor, ct);
        var u = await db.Users.SingleAsync(u => u.Id == Actor, ct);
        var version = int.Parse(User.FindFirstValue("auth_version") ?? "0");
        if (u.SecurityVersion != version) return Unauthorized();
        if (!CurrentSession(u)) return Unauthorized();
        if (!Verify(u, input.CurrentPassword)) return BadRequest(new { message = "Mật khẩu hiện tại không đúng." });
        u.PasswordHash = hasher.HashPassword(u, input.NewPassword); u.SecurityVersion++; u.LastResetRequestId = null; u.LastResetCodeHash = "";
        await db.SaveChangesAsync(ct); await tx.CommitAsync(ct); return Ok(new { message = "Đã đổi mật khẩu. Đăng nhập lại bằng mật khẩu mới." });
    }
    [HttpPost("recovery-code"), Authorize]
    public async Task<IActionResult> RecoveryCode(RecoveryCodeRequest input, CancellationToken ct)
    {
        var hash = AccountIdentity.CodeHash(input.NewRecoveryCode); if (hash.Length == 0) return BadRequest();
        await using var tx = await db.Database.BeginTransactionAsync(ct); await StaffAccess.LockAsync(db, Actor, ct);
        var u = await db.Users.SingleAsync(u => u.Id == Actor, ct);
        if (!CurrentSession(u)) return Unauthorized();
        if (!Verify(u, input.CurrentPassword)) return BadRequest(new { message = "Mật khẩu hiện tại không đúng." });
        if (AccountIdentity.Matches(u.RecoveryHash, hash)) return Ok(await Profile(u, ct));
        if (input.Revision != Convert.ToBase64String(u.Revision)) return Changed();
        u.RecoveryHash = hash; u.RecoveryFailures = 0; u.RecoveryLockedUntil = null; u.LastResetRequestId = null; u.LastResetCodeHash = "";
        await db.SaveChangesAsync(ct); await tx.CommitAsync(ct); return Ok(await Profile(u, ct));
    }
    [HttpPost("reset-password"), AllowAnonymous]
    public async Task<IActionResult> ResetPassword(ResetAccountRequest input, CancellationToken ct)
    {
        var old = AccountIdentity.CodeHash(input.RecoveryCode); var next = AccountIdentity.CodeHash(input.NewRecoveryCode);
        if (input.RequestId == Guid.Empty || old.Length == 0 || next.Length == 0 || AccountIdentity.Matches(old, next) || !AccountIdentity.Password(input.NewPassword)) return BadRequest(new { message = "Kiểm tra mã khôi phục và mật khẩu mới 8–128 ký tự gồm chữ và số." });
        var id = AccountIdentity.Normalize(input.Identifier);
        var uid = await db.Users.Where(u => u.Identifier == id || u.Phone == id || u.Email == id).Select(u => (Guid?)u.Id).SingleOrDefaultAsync(ct);
        if (uid is null) return BadRequest(new { message = "Không xác minh được thông tin khôi phục." });
        await using var tx = await db.Database.BeginTransactionAsync(ct); await StaffAccess.LockAsync(db, uid.Value, ct);
        var u = await db.Users.SingleAsync(u => u.Id == uid, ct);
        var employerActive = u.Role != "employee" || await db.StaffProfiles.AnyAsync(s => s.UserId == u.Id && db.Users.Any(o => o.Id == s.OwnerId && o.Active), ct);
        if (!u.Active || !employerActive) return BadRequest(new { message = "Không xác minh được thông tin khôi phục." });
        if (u.LastResetRequestId == input.RequestId && AccountIdentity.Matches(u.LastResetCodeHash, old) && AccountIdentity.Matches(u.RecoveryHash, next) && Verify(u, input.NewPassword)) return Ok(new { message = "Đã khôi phục mật khẩu. Vui lòng đăng nhập lại." });
        if (u.RecoveryLockedUntil > DateTimeOffset.UtcNow) return BadRequest(new { message = "Không xác minh được thông tin khôi phục. Thử lại sau 15 phút." });
        if (!AccountIdentity.Matches(u.RecoveryHash, old))
        {
            if (u.RecoveryLockedUntil is not null) { u.RecoveryFailures = 0; u.RecoveryLockedUntil = null; }
            u.RecoveryFailures++; if (u.RecoveryFailures >= 5) u.RecoveryLockedUntil = DateTimeOffset.UtcNow.AddMinutes(15);
            await db.SaveChangesAsync(ct); await tx.CommitAsync(ct); return BadRequest(new { message = "Không xác minh được thông tin khôi phục." });
        }
        u.PasswordHash = hasher.HashPassword(u, input.NewPassword); u.SecurityVersion++; u.RecoveryHash = next; u.RecoveryFailures = 0; u.RecoveryLockedUntil = null;
        u.LastResetRequestId = input.RequestId; u.LastResetCodeHash = old;
        await db.SaveChangesAsync(ct); await tx.CommitAsync(ct); return Ok(new { message = "Đã khôi phục mật khẩu. Vui lòng đăng nhập lại." });
    }
}
