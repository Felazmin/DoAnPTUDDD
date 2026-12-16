using System.Security.Claims;
using Microsoft.AspNetCore.Authentication.BearerToken;
using Microsoft.EntityFrameworkCore;
using Microsoft.Data.SqlClient;
namespace SportMatchAPI.Data;

public sealed record FirebaseLoginInput(string? IdToken,bool Consent=false,string? Name=null,string? Phone=null);
public sealed class FirebaseAccountService(SportMatchDbContext db,IFirebaseIdentityVerifier verifier){
    public async Task<ApiUser> Exchange(FirebaseLoginInput input,CancellationToken ct){
        if(input.IdToken is not {Length:>0 and <=16384})throw new FirebaseLoginFailure(400,"invalid_input","Thông tin đăng nhập không hợp lệ.");
        var identity=await verifier.Verify(input.IdToken,ct);
        if(identity.ProjectId!=verifier.ProjectId||identity.Uid.Length is <1 or >128||identity.Uid.Any(char.IsControl))throw new FirebaseLoginFailure(401,"firebase_invalid_token","Không xác minh được tài khoản Google.");
        if(identity.Provider!="google.com"&&identity.Provider!="password")throw new FirebaseLoginFailure(400,"unsupported_provider","Phương thức đăng nhập này chưa được hỗ trợ.");
        var email=AccountIdentity.Normalize(identity.Email);
        if(!identity.EmailVerified||!AccountIdentity.IsEmail(email))throw new FirebaseLoginFailure(403,"email_unverified","Tài khoản Google cần có địa chỉ email đã xác minh.");
        await using var tx=await db.Database.BeginTransactionAsync(ct);
        await AccountIdentity.LockIdentities(db,ct);
        var link=await db.Set<FirebaseIdentity>().SingleOrDefaultAsync(l=>l.ProjectId==identity.ProjectId&&l.Uid==identity.Uid,ct);
        if(link!=null){
            var existing=await db.Users.SingleAsync(u=>u.Id==link.UserId,ct);
            if(!existing.Active||existing.Role=="employee"&&!await db.StaffProfiles.AnyAsync(s=>s.UserId==existing.Id&&db.Users.Any(o=>o.Id==s.OwnerId&&o.Active),ct))throw new FirebaseLoginFailure(401,"account_unavailable","Tài khoản hiện không thể đăng nhập. Vui lòng liên hệ hỗ trợ.");
            // SQL profile/permissions remain authoritative; no automatic overwrites from Google.
            await tx.CommitAsync(ct);return existing;
        }
        if(await db.Users.AnyAsync(u=>u.Identifier==email||u.Email==email||u.Phone==email,ct)||await db.Set<FirebaseIdentity>().AnyAsync(l=>l.VerifiedEmail==email,ct))throw new FirebaseLoginFailure(409,"account_link_required","Email này đã có tài khoản SportMatch. Vui lòng đăng nhập bằng tài khoản hiện có.");
        if(!input.Consent)throw new FirebaseLoginFailure(409,"profile_required","Vui lòng bổ sung thông tin và đồng ý điều khoản để tạo tài khoản.");
        var name=(input.Name??identity.Name).Trim();var phone=AccountIdentity.Normalize(input.Phone??"");
        if(name.Length is <2 or >100||name.Any(char.IsControl)||!AccountIdentity.IsPhone(phone))throw new FirebaseLoginFailure(400,"invalid_profile","Nhập họ tên 2–100 ký tự và số điện thoại Việt Nam hợp lệ.");
        if(await db.Users.AnyAsync(u=>u.Identifier==phone||u.Phone==phone||u.Email==phone,ct))throw new FirebaseLoginFailure(409,"contact_in_use","Thông tin liên hệ đã được sử dụng. Vui lòng kiểm tra lại.");
        var user=new ApiUser{Id=Guid.NewGuid(),Identifier=email,Email=email,DisplayName=name,Phone=phone,Role="customer",Active=true,PasswordHash="",RegisteredAt=DateTimeOffset.UtcNow};
        db.Users.Add(user);db.Add(new FirebaseIdentity{ProjectId=identity.ProjectId,Uid=identity.Uid,UserId=user.Id,Provider=identity.Provider,PasswordEnabled=identity.Provider=="password",VerifiedEmail=email,LinkedAt=DateTimeOffset.UtcNow});
        try { await db.SaveChangesAsync(ct); }
        catch(DbUpdateException e) when(e.InnerException is SqlException {Number:2601 or 2627}) {
            throw new FirebaseLoginFailure(409,"identity_conflict","Thông tin tài khoản vừa được sử dụng. Vui lòng kiểm tra và thử lại.");
        }
        await tx.CommitAsync(ct);return user;
    }
    public static ClaimsPrincipal Principal(ApiUser user)=>new(new ClaimsIdentity(new[]{
        new Claim(ClaimTypes.NameIdentifier,user.Id.ToString()),new Claim(ClaimTypes.Name,user.DisplayName),
        new Claim(ClaimTypes.Role,user.Role),new Claim("auth_version",user.SecurityVersion.ToString()),
    },BearerTokenDefaults.AuthenticationScheme));
}
