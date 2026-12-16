using System.Security.Claims;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;
using SportMatchAPI.Data;
namespace SportMatchAPI.Controllers;
public sealed record FirebaseLinkAuthorizeInput(string? CurrentPassword,string Provider="google.com");
[ApiController,Authorize,Route("api/auth/firebase/link"),RequestSizeLimit(24000)]
public sealed class FirebaseLinkController(FirebaseLinkService links):ControllerBase {
    Guid Actor=>Guid.Parse(User.FindFirstValue(ClaimTypes.NameIdentifier)!);
    int Version=>int.TryParse(User.FindFirstValue("auth_version"),out var v)?v:0;
    string Role=>User.FindFirstValue(ClaimTypes.Role)??"";
    async Task<IActionResult> Run(Func<Task<object>> action){try{return Ok(await action());}catch(FirebaseLoginFailure e){return StatusCode(e.Status,new{code=e.Code,message=e.Message});}}
    [HttpGet]public Task<IActionResult> Status(CancellationToken ct,[FromQuery]string provider="google.com")=>Run(async()=>await links.Status(Actor,Version,Role,ct,provider));
    [HttpPost("authorize"),EnableRateLimiting("account")]
    public Task<IActionResult> AuthorizeLink(FirebaseLinkAuthorizeInput r,CancellationToken ct)=>Run(async()=>{var v=await links.Authorize(Actor,Version,Role,r.CurrentPassword,ct,r.Provider);return new{authorization=v.Authorization,expiresAt=v.Expires,projectId=v.ProjectId};});
    [HttpPost,EnableRateLimiting("account")]
    public Task<IActionResult> Link(FirebaseLinkInput r,CancellationToken ct)=>Run(async()=>await links.Link(Actor,Version,Role,r,ct));
}
