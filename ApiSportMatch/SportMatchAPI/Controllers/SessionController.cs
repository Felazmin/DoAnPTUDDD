using System.Security.Claims;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;
using SportMatchAPI.Data;
namespace SportMatchAPI.Controllers;
public sealed record SessionRefreshInput(string? RefreshToken,string? IdToken=null);
[ApiController,Route("api/auth/session"),RequestSizeLimit(20000)]
public sealed class SessionController(ApiSessions sessions):ControllerBase {
 [HttpPost("refresh"),AllowAnonymous,EnableRateLimiting("session-refresh")]
 public async Task<IActionResult> Refresh(SessionRefreshInput input,CancellationToken ct){try{return Ok(await sessions.Refresh(input.RefreshToken,input.IdToken,ct));}catch(FirebaseLoginFailure e){return StatusCode(e.Status,new{code=e.Code,message=e.Message});}}
 [HttpPost("logout"),AllowAnonymous,EnableRateLimiting("account")]
 public async Task<IActionResult> Logout(SessionRefreshInput input,CancellationToken ct){await sessions.Logout(input.RefreshToken,ct);return Ok(new{done=true});}
 [HttpPost("logout-all"),Authorize,EnableRateLimiting("account")]
 public async Task<IActionResult> LogoutAll(CancellationToken ct){try{await sessions.LogoutAll(Guid.Parse(User.FindFirstValue(ClaimTypes.NameIdentifier)!),int.Parse(User.FindFirstValue("auth_version")??"0"),ct);return Ok(new{done=true});}catch(FirebaseLoginFailure e){return StatusCode(e.Status,new{code=e.Code,message=e.Message});}}
}
