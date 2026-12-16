using System.Security.Claims;
using System.Security.Cryptography;
using System.Text;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Authentication.BearerToken;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;
namespace SportMatchAPI.Data;

public sealed class ApiSession {
 public Guid Id {get;set;} public Guid UserId {get;set;} public int Version {get;set;}
 public string Role {get;set;}=""; public string SecretHash {get;set;}="";
 public string? ProjectId {get;set;} public string? Uid {get;set;} public long AuthTime {get;set;}
 public bool Revoked {get;set;} public DateTimeOffset Expires {get;set;} public DateTimeOffset CreatedAt {get;set;}
 public static void Configure(ModelBuilder m)=>m.Entity<ApiSession>(e=>{
  e.HasKey(s=>s.Id);e.Property(s=>s.Role).HasMaxLength(20);e.Property(s=>s.SecretHash).HasMaxLength(64);
  e.Property(s=>s.ProjectId).HasMaxLength(64);e.Property(s=>s.Uid).HasMaxLength(128).UseCollation("Latin1_General_100_BIN2");
  e.HasIndex(s=>new{s.UserId,s.Revoked});e.HasOne<ApiUser>().WithMany().HasForeignKey(s=>s.UserId).OnDelete(DeleteBehavior.Restrict);
 });
}
public sealed record SessionTokens(string AccessToken,int ExpiresIn,string RefreshToken,string? FirebaseUid,string? ProjectId,string UserId,string Role);
public interface IFirebaseSessionState {Task<bool> Valid(string uid,long authTime,CancellationToken ct); Task Revoke(string uid,CancellationToken ct);}
public sealed class ApiSessions(SportMatchDbContext db,IFirebaseIdentityVerifier verifier,IFirebaseSessionState state,IOptionsMonitor<BearerTokenOptions> options,TimeProvider clock) {
 static FirebaseLoginFailure Expired()=>new(401,"session_expired","Phiên đăng nhập đã hết hiệu lực. Vui lòng đăng nhập lại.");
 static string Hash(string s)=>Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(s)));
 public async Task<bool> Valid(Guid id,CancellationToken ct){
  var s=await db.Set<ApiSession>().AsNoTracking().SingleOrDefaultAsync(s=>s.Id==id&&!s.Revoked&&s.Expires>clock.GetUtcNow(),ct);
  if(s==null||!await db.Users.AnyAsync(u=>u.Id==s.UserId&&u.Active&&u.SecurityVersion==s.Version&&u.Role==s.Role,ct))return false;
  if(s.Role=="employee"&&!await db.StaffProfiles.AnyAsync(p=>p.UserId==s.UserId&&db.Users.Any(o=>o.Id==p.OwnerId&&o.Active),ct))return false;
  if(s.Uid!=null){
   if(s.ProjectId!=verifier.ProjectId||!await db.Set<FirebaseIdentity>().AnyAsync(l=>l.ProjectId==s.ProjectId&&l.Uid==s.Uid&&l.UserId==s.UserId,ct))return false;
   if(!await state.Valid(s.Uid,s.AuthTime,ct)){await db.Set<ApiSession>().Where(x=>x.Id==id).ExecuteUpdateAsync(v=>v.SetProperty(x=>x.Revoked,true),ct);return false;}
  }
  return true;
 }
 SessionTokens Tokens(ApiSession s,ApiUser u,string secret){
  var principal=FirebaseAccountService.Principal(u);((ClaimsIdentity)principal.Identity!).AddClaim(new("session_id",s.Id.ToString()));
  var ticket=new AuthenticationTicket(principal,new AuthenticationProperties{ExpiresUtc=clock.GetUtcNow().AddMinutes(15)},BearerTokenDefaults.AuthenticationScheme);
  var access=options.Get(BearerTokenDefaults.AuthenticationScheme).BearerTokenProtector.Protect(ticket);
  return new(access,900,s.Id+"."+secret,s.Uid,s.ProjectId,u.Id.ToString(),u.Role);
 }
 public async Task<SessionTokens> Create(ApiUser u,VerifiedFirebaseIdentity? firebase,CancellationToken ct){
  await using var tx=await db.Database.BeginTransactionAsync(ct);await StaffAccess.LockAsync(db,u.Id,ct);
  var fresh=await db.Users.AsNoTracking().SingleAsync(x=>x.Id==u.Id,ct);
  if(fresh.Role=="employee"&&!await db.StaffProfiles.AnyAsync(p=>p.UserId==fresh.Id&&db.Users.Any(o=>o.Id==p.OwnerId&&o.Active),ct))throw Expired();
  if(!fresh.Active||fresh.SecurityVersion!=u.SecurityVersion||fresh.Role!=u.Role)throw Expired();
  if(firebase!=null&&(firebase.AuthTimeSeconds==null||firebase.ProjectId!=verifier.ProjectId||!await db.Set<FirebaseIdentity>().AnyAsync(l=>l.UserId==u.Id&&l.ProjectId==firebase.ProjectId&&l.Uid==firebase.Uid,ct)))throw Expired();
  var secret=Convert.ToHexString(RandomNumberGenerator.GetBytes(32));
  var s=new ApiSession{Id=Guid.NewGuid(),UserId=u.Id,Version=u.SecurityVersion,Role=u.Role,SecretHash=Hash(secret),ProjectId=firebase?.ProjectId,Uid=firebase?.Uid,AuthTime=firebase?.AuthTimeSeconds??0,CreatedAt=clock.GetUtcNow(),Expires=clock.GetUtcNow().AddDays(7)};
  db.Add(s);await db.SaveChangesAsync(ct);await tx.CommitAsync(ct);return Tokens(s,fresh,secret);
 }
 async Task<(ApiSession,string)> Read(string? refresh,CancellationToken ct){
  if(refresh is not {Length:>0 and <=120})throw Expired();var parts=refresh.Split('.');
  if(parts.Length!=2||!Guid.TryParse(parts[0],out var id)||parts[1].Length!=64)throw Expired();
  var s=await db.Set<ApiSession>().SingleOrDefaultAsync(s=>s.Id==id,ct);
  if(s==null||!CryptographicOperations.FixedTimeEquals(Encoding.ASCII.GetBytes(s.SecretHash),Encoding.ASCII.GetBytes(Hash(parts[1]))))throw Expired();
  return(s,parts[1]);
 }
 public async Task<SessionTokens> Refresh(string? refresh,string? idToken,CancellationToken ct){
  var (s,secret)=await Read(refresh,ct);
  if(!await Valid(s.Id,ct))throw Expired();
  if(s.Uid!=null){
   if(idToken is not {Length:>0 and <=16384})throw Expired();var f=await verifier.Verify(idToken,ct);
   if(f.Uid!=s.Uid||f.ProjectId!=s.ProjectId||!f.EmailVerified||f.AuthTimeSeconds!=s.AuthTime||f.Provider is not ("google.com" or "password"))throw Expired();
  }
  await using var tx=await db.Database.BeginTransactionAsync(ct);await StaffAccess.LockAsync(db,s.UserId,ct);
  if(!await Valid(s.Id,ct))throw Expired();var u=await db.Users.AsNoTracking().SingleAsync(u=>u.Id==s.UserId,ct);
  var result=Tokens(s,u,secret);await tx.CommitAsync(ct);return result;
 }
 public async Task Logout(string? refresh,CancellationToken ct){
  try{var(s,_)=await Read(refresh,ct);await db.Set<ApiSession>().Where(x=>x.Id==s.Id).ExecuteUpdateAsync(v=>v.SetProperty(x=>x.Revoked,true),ct);
   await db.Set<PushDevice>().Where(d=>d.SessionId==s.Id).ExecuteUpdateAsync(v=>v.SetProperty(d=>d.Active,false).SetProperty(d=>d.TokenHash,(string?)null).SetProperty(d=>d.TokenCipher,""),ct);
  }catch(FirebaseLoginFailure){} // Idempotent; do not reveal whether a grant existed.
 }
 public async Task LogoutAll(Guid actor,int version,CancellationToken ct){
  await using var tx=await db.Database.BeginTransactionAsync(ct);await StaffAccess.LockAsync(db,actor,ct);
  var u=await db.Users.SingleAsync(u=>u.Id==actor,ct);if(u.SecurityVersion!=version)throw Expired();
  var links=await db.Set<FirebaseIdentity>().AsNoTracking().Where(l=>l.UserId==actor&&l.ProjectId==verifier.ProjectId).Select(l=>l.Uid).ToArrayAsync(ct);
  foreach(var uid in links)await state.Revoke(uid,ct);
  u.SecurityVersion++;await db.Set<ApiSession>().Where(s=>s.UserId==actor).ExecuteUpdateAsync(v=>v.SetProperty(s=>s.Revoked,true),ct);
  await db.Set<PushDevice>().Where(d=>d.UserId==actor).ExecuteUpdateAsync(v=>v.SetProperty(d=>d.Active,false).SetProperty(d=>d.TokenHash,(string?)null).SetProperty(d=>d.TokenCipher,""),ct);
  await db.SaveChangesAsync(ct);await tx.CommitAsync(ct);
 }
}
