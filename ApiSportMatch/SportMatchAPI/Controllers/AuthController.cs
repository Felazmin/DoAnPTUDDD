using System.Security.Claims;
using Microsoft.AspNetCore.Authentication.BearerToken;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;
using Microsoft.EntityFrameworkCore;
using SportMatchAPI.Contracts;
using SportMatchAPI.Data;

namespace SportMatchAPI.Controllers;

[ApiController, Route("api/auth")]
public sealed class AuthController(SportMatchDbContext db, IPasswordHasher<ApiUser> hasher, ApiSessions sessions) : ControllerBase
{
    [HttpPost("login"), AllowAnonymous, EnableRateLimiting("login")]
    public async Task<IActionResult> Login(LoginRequest input, CancellationToken ct)
    {
        var identifier = AccountIdentity.Normalize(input.Identifier);
        var user = await db.Users.SingleOrDefaultAsync(
            u => u.Identifier == identifier || u.Phone == identifier || u.Email == identifier, ct);
        if (user is null || !user.Active || user.PasswordHash.Length==0 ||
            hasher.VerifyHashedPassword(user, user.PasswordHash, input.Password) == PasswordVerificationResult.Failed)
            return Unauthorized(new { message = "Tài khoản hoặc mật khẩu không đúng." });
        if (user.Role == "employee" && !await db.StaffProfiles.AnyAsync(s => s.UserId == user.Id && db.Users.Any(o => o.Id == s.OwnerId && o.Active), ct)) return Unauthorized();
        var identity = new ClaimsIdentity([
            new Claim(ClaimTypes.NameIdentifier, user.Id.ToString()),
            new Claim(ClaimTypes.Name, user.DisplayName),
            new Claim(ClaimTypes.Role, user.Role),
            new Claim("auth_version",user.SecurityVersion.ToString()),
        ], BearerTokenDefaults.AuthenticationScheme);
        return Ok(await sessions.Create(user,null,ct));
    }

    [HttpGet("me"), Authorize]
    public async Task<IActionResult> Me(CancellationToken ct)
    {
        var id = Guid.Parse(User.FindFirstValue(ClaimTypes.NameIdentifier)!);
        var u = await db.Users.AsNoTracking().SingleAsync(u => u.Id == id, ct);
        var staff = await db.StaffProfiles.AsNoTracking().SingleOrDefaultAsync(s => s.UserId == id, ct);
        return Ok(new { u.Id, u.Identifier, u.DisplayName, u.Role, u.Phone, u.Email, u.BirthYear,u.AvatarFileId, u.RegisteredAt, revision = Convert.ToBase64String(u.Revision), recoveryConfigured = u.RecoveryHash.Length > 0, contactVerified = false, hasLocalPassword = u.PasswordHash.Length>0, permissions = staff is null ? Array.Empty<string>() : StaffAccess.Granted(staff), venueIds = staff is null ? Array.Empty<string>() : await db.StaffVenues.Where(s => s.UserId == id).Select(s => s.VenueId).ToArrayAsync(ct) });
    }
}
