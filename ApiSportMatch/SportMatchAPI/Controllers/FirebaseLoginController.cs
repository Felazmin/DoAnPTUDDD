using Microsoft.AspNetCore.Authentication.BearerToken;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;
using SportMatchAPI.Data;
namespace SportMatchAPI.Controllers;

[ApiController,Route("api/auth/firebase"),RequestSizeLimit(24000)]
public sealed class FirebaseLoginController(IFirebaseIdentityVerifier verifier,FirebaseAccountService accounts,ApiSessions sessions):ControllerBase {
    [HttpGet("config"),AllowAnonymous]
    public IActionResult Config()=>Ok(new{enabled=verifier.Ready,projectId=verifier.ProjectId,provider="google.com",providers=new[]{"google.com","password"}});
    [HttpPost,AllowAnonymous,EnableRateLimiting("login")]
    public async Task<IActionResult> Exchange(FirebaseLoginInput input,CancellationToken ct){
        try{var user=await accounts.Exchange(input,ct);var identity=await verifier.Verify(input.IdToken!,ct);return Ok(await sessions.Create(user,identity,ct));}
        catch(FirebaseLoginFailure e){return StatusCode(e.Status,new{code=e.Code,message=e.Message});}
    }
}
