using System.Security.Cryptography;
using System.Text.Json;
using Microsoft.AspNetCore.DataProtection;
using Microsoft.AspNetCore.Identity;
using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;
namespace SportMatchAPI.Data;

public sealed class FirebaseLinkAction {
    public Guid Id {get;set;} public Guid UserId {get;set;} public string Hash {get;set;}="";
    public DateTimeOffset CreatedAt {get;set;}
}
public sealed record FirebaseLinkGrant(Guid Actor,int Version,string Role,Guid Nonce,long Expires,string Provider="google.com");
public sealed class FirebaseLinkTickets(IDataProtectionProvider provider,TimeProvider clock){
    readonly IDataProtector protector=provider.CreateProtector("SportMatch.FirebaseLinkGrant.v1");
    public (string Token,DateTimeOffset Expires) Issue(ApiUser user,string provider="google.com"){
        var expiry=clock.GetUtcNow().AddMinutes(5);
        return(protector.Protect(JsonSerializer.Serialize(new FirebaseLinkGrant(user.Id,user.SecurityVersion,user.Role,Guid.NewGuid(),expiry.ToUnixTimeSeconds(),provider))),expiry);
    }
    public FirebaseLinkGrant Read(string? value){
        try {
            if(value is not {Length:>0 and <=4096})throw new CryptographicException();
            var grant=JsonSerializer.Deserialize<FirebaseLinkGrant>(protector.Unprotect(value));
            if(grant==null||grant.Actor==Guid.Empty||grant.Nonce==Guid.Empty||grant.Expires<=clock.GetUtcNow().ToUnixTimeSeconds())throw new CryptographicException();
            return grant;
        }catch(Exception e) when(e is CryptographicException or JsonException or FormatException){
            throw new FirebaseLoginFailure(409,"link_authorization_expired","Phiên xác nhận đã hết hạn hoặc không hợp lệ. Vui lòng nhập lại mật khẩu.");
        }
    }
}
public sealed record FirebaseLinkInput(Guid RequestId,string? Authorization,string? IdToken,string Provider="google.com");
public sealed record FirebaseLinkStatus(bool Enabled,string ProjectId,bool Linked,string? Email,DateTimeOffset? LinkedAt,bool CanLink,bool HasLocalPassword,bool GoogleLinked=false);
public sealed class FirebaseLinkService(SportMatchDbContext db,IFirebaseIdentityVerifier verifier,IPasswordHasher<ApiUser> hasher,FirebaseLinkTickets tickets,TimeProvider clock){
    async Task<ApiUser> Current(Guid actor,int version,string role,CancellationToken ct){
        var u=await db.Users.SingleOrDefaultAsync(u=>u.Id==actor&&u.Active&&u.SecurityVersion==version&&u.Role==role,ct);
        if(u==null||u.Role=="employee"&&!await db.StaffProfiles.AnyAsync(s=>s.UserId==actor&&db.Users.Any(o=>o.Id==s.OwnerId&&o.Active),ct))throw new FirebaseLoginFailure(401,"session_expired","Phiên đăng nhập đã hết hiệu lực. Vui lòng đăng nhập lại.");
        return u;
    }
    public async Task<FirebaseLinkStatus> Status(Guid actor,int version,string role,CancellationToken ct,string provider="google.com"){
        var user=await Current(actor,version,role,ct);
        var row=await db.Set<FirebaseIdentity>().AsNoTracking().SingleOrDefaultAsync(l=>l.UserId==actor&&l.ProjectId==verifier.ProjectId,ct);
        var linked=row!=null&&(provider=="password"?row.PasswordEnabled:row.Provider=="google.com");
        return new(verifier.Ready,verifier.ProjectId,linked,row?.VerifiedEmail,row?.LinkedAt,!linked&&user.PasswordHash.Length>0&&verifier.Ready,user.PasswordHash.Length>0,row?.Provider=="google.com");
    }
    public async Task<(string Authorization,DateTimeOffset Expires,string ProjectId)> Authorize(Guid actor,int version,string role,string? password,CancellationToken ct,string provider="google.com"){
        if(provider is not ("google.com" or "password"))throw new FirebaseLoginFailure(400,"unsupported_provider","Phương thức không hợp lệ.");
        if(password is not {Length:>=8 and <=128})throw new FirebaseLoginFailure(400,"password_required","Nhập mật khẩu hiện tại của tài khoản SportMatch.");
        if(!verifier.Ready)throw new FirebaseLoginFailure(503,"firebase_unavailable","Liên kết Google hiện chưa sẵn sàng.");
        await using var tx=await db.Database.BeginTransactionAsync(ct);await StaffAccess.LockAsync(db,actor,ct);
        var u=await Current(actor,version,role,ct);
        bool valid=false;try{valid=u.PasswordHash.Length>0&&hasher.VerifyHashedPassword(u,u.PasswordHash,password)!=PasswordVerificationResult.Failed;}catch(FormatException){}
        if(!valid)throw new FirebaseLoginFailure(400,"password_invalid","Mật khẩu hiện tại chưa đúng.");
        if(await db.Set<FirebaseIdentity>().AnyAsync(l=>l.UserId==actor&&l.ProjectId==verifier.ProjectId&&(provider=="password"?l.PasswordEnabled:l.Provider=="google.com"),ct))throw new FirebaseLoginFailure(409,"already_linked","Phương thức đăng nhập đã được liên kết. Vui lòng tải lại trạng thái.");
        var grant=tickets.Issue(u,provider);await tx.CommitAsync(ct);return(grant.Token,grant.Expires,verifier.ProjectId);
    }
    public async Task<FirebaseLinkStatus> Link(Guid actor,int version,string role,FirebaseLinkInput input,CancellationToken ct){
        if(input.RequestId==Guid.Empty||input.IdToken is not {Length:>0 and <=16384})throw new FirebaseLoginFailure(400,"invalid_input","Thông tin liên kết không hợp lệ.");
        var grant=tickets.Read(input.Authorization);
        if(grant.Actor!=actor||grant.Version!=version||grant.Role!=role||grant.Provider!=input.Provider)throw new FirebaseLoginFailure(403,"link_actor_mismatch","Phiên xác nhận không thuộc tài khoản hiện tại.");
        var identity=await verifier.Verify(input.IdToken,ct);
        if(identity.ProjectId!=verifier.ProjectId||identity.Uid.Length is <1 or >128||identity.Uid.Any(char.IsControl)||input.Provider is not ("google.com" or "password")||identity.Provider!=input.Provider||!identity.EmailVerified||!AccountIdentity.IsEmail(identity.Email))throw new FirebaseLoginFailure(403,"google_identity_invalid","Cần xác thực đúng phương thức Firebase và email đã xác minh.");
        var now=clock.GetUtcNow().ToUnixTimeSeconds();
        if(identity.AuthTimeSeconds==null||identity.AuthTimeSeconds<now-300||identity.AuthTimeSeconds>now+30)throw new FirebaseLoginFailure(409,"google_reauth_required","Vui lòng chọn và xác thực lại tài khoản Google để liên kết.");
        var email=AccountIdentity.Normalize(identity.Email);
        await using var tx=await db.Database.BeginTransactionAsync(ct);
        await AccountIdentity.LockIdentities(db,ct);await StaffAccess.LockAsync(db,actor,ct);
        await Current(actor,version,role,ct);
        if(grant.Expires<=clock.GetUtcNow().ToUnixTimeSeconds())throw new FirebaseLoginFailure(409,"link_authorization_expired","Phiên xác nhận đã hết hạn. Vui lòng nhập lại mật khẩu.");
        var hash=SocialRules.Hash(new{actor,identity.ProjectId,identity.Uid,grant.Nonce,input.Provider});
        var action=await db.Set<FirebaseLinkAction>().SingleOrDefaultAsync(a=>a.Id==input.RequestId,ct);
        if(action!=null&&(action.UserId!=actor||action.Hash!=hash))throw new FirebaseLoginFailure(409,"request_conflict","Mã yêu cầu đã được dùng cho nội dung khác.");
        var byUid=await db.Set<FirebaseIdentity>().SingleOrDefaultAsync(l=>l.ProjectId==identity.ProjectId&&l.Uid==identity.Uid,ct);
        if(byUid!=null&&byUid.UserId!=actor)throw new FirebaseLoginFailure(409,"google_in_use","Tài khoản Google đã liên kết với tài khoản SportMatch khác.");
        var existing=await db.Set<FirebaseIdentity>().SingleOrDefaultAsync(l=>l.ProjectId==identity.ProjectId&&l.UserId==actor,ct);
        if(existing!=null&&existing.Uid!=identity.Uid)throw new FirebaseLoginFailure(409,"already_linked","Tài khoản đã liên kết một danh tính Firebase khác. Không thể tự thay thế liên kết.");
        if(await db.Users.AnyAsync(u=>u.Id!=actor&&(u.Identifier==email||u.Email==email||u.Phone==email),ct)||await db.Set<FirebaseIdentity>().AnyAsync(l=>l.UserId!=actor&&l.VerifiedEmail==email,ct))throw new FirebaseLoginFailure(409,"google_email_conflict","Email Google đã thuộc tài khoản SportMatch khác. Không thể tự gộp tài khoản.");
        if(existing==null)db.Add(new FirebaseIdentity{ProjectId=identity.ProjectId,Uid=identity.Uid,UserId=actor,Provider=identity.Provider,PasswordEnabled=identity.Provider=="password",VerifiedEmail=email,LinkedAt=clock.GetUtcNow()});
        else {existing.VerifiedEmail=email;if(identity.Provider=="password")existing.PasswordEnabled=true;else existing.Provider="google.com";}
        if(action==null)db.Add(new FirebaseLinkAction{Id=input.RequestId,UserId=actor,Hash=hash,CreatedAt=clock.GetUtcNow()});
        try{await db.SaveChangesAsync(ct);}catch(DbUpdateException e)when(e.InnerException is SqlException{Number:2601 or 2627}){throw new FirebaseLoginFailure(409,"identity_conflict","Liên kết vừa được thay đổi. Vui lòng tải lại trạng thái.");}
        await tx.CommitAsync(ct);return await Status(actor,version,role,ct,input.Provider);
    }
}
