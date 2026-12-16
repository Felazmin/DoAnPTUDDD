using System.Text.Json;
using System.Security.Claims;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using SportMatchAPI.Controllers;
using SportMatchAPI.Contracts;
using Microsoft.AspNetCore.DataProtection;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
namespace SportMatchAPI.Data;
public static class FirebasePasswordLinkSqlTests {
    sealed class Clock:TimeProvider {public DateTimeOffset Now=DateTimeOffset.UtcNow;public override DateTimeOffset GetUtcNow()=>Now;}
    sealed class Verifier:IFirebaseIdentityVerifier {
        public bool Ready{get;set;}=true;public string ProjectId=>"sportmatch-link-sql-tests";
        public required VerifiedFirebaseIdentity Identity;public FirebaseLoginFailure? Failure;public Func<VerifiedFirebaseIdentity>? Evaluate;
        public Task<VerifiedFirebaseIdentity> Verify(string token,CancellationToken ct){if(Failure!=null)throw Failure;return Task.FromResult(Evaluate?.Invoke()??Identity);}
    }
    public static async Task Run(SportMatchDbContext db){
        int checks=0;void Need(bool ok,string label){if(!ok)throw new InvalidOperationException("FAIL "+label);checks++;Console.WriteLine("PASS "+label);}
        var ids=new List<Guid>();var marker="fblink-"+Guid.NewGuid().ToString("N");
        var clock=new Clock();var hasher=new PasswordHasher<ApiUser>();var tickets=new FirebaseLinkTickets(new EphemeralDataProtectionProvider(),clock);
        var verified=new Verifier{Identity=new("sportmatch-link-sql-tests",marker,"google."+Guid.NewGuid()+"@example.invalid",true,"password","Tên Google",clock.Now.ToUnixTimeSeconds())};
        FirebaseLinkService Service(SportMatchDbContext? context=null,Verifier? v=null)=>new(context??db,v??verified,hasher,tickets,clock);
        async Task<ApiUser> User(string role="customer"){
            var u=new ApiUser{Id=Guid.NewGuid(),Identifier=marker+"-"+ids.Count+"@example.invalid",Email=marker+"-"+ids.Count+"@example.invalid",Phone="090"+Random.Shared.Next(1000000,9999999),DisplayName="Kiểm thử liên kết "+role,Role=role,PasswordHash="",RecoveryHash=new string('A',64),RegisteredAt=clock.Now.AddDays(-10)};
            u.PasswordHash=hasher.HashPassword(u,"Demo1234");ids.Add(u.Id);db.Add(u);await db.SaveChangesAsync();db.ChangeTracker.Clear();return u;
        }
        async Task<string> Grant(ApiUser u){db.ChangeTracker.Clear();return(await Service().Authorize(u.Id,u.SecurityVersion,u.Role,"Demo1234",default,"password")).Authorization;}
        async Task<int> Error(Func<Task> call,string code){db.ChangeTracker.Clear();try{await call();throw new InvalidOperationException("Expected failure "+code);}catch(FirebaseLoginFailure e){Need(e.Code==code,"reject "+code);return e.Status;}}
        FirebaseLinkInput Input(string grant)=>new(Guid.NewGuid(),grant,"fake-signed-token-for-sql-only","password");
        try{
            var customer=await User();var other=await User();var owner=await User("owner");var admin=await User("admin");var employee=await User("employee");
            db.Add(new StaffProfile{UserId=employee.Id,OwnerId=owner.Id,Schedule=true,Attendance=true});await db.SaveChangesAsync();
            var status=await Service().Status(customer.Id,0,"customer",default,"password");Need(!status.Linked&&status.CanLink&&status.HasLocalPassword,"legacy customer initially eligible for linking");
            Need(await Error(async()=>{await Service().Authorize(customer.Id,0,"customer","wrongpassword",default,"password");},"password_invalid")==400,"wrong password does not issue proof");
            Need(!await db.Set<FirebaseIdentity>().AnyAsync(l=>l.UserId==customer.Id),"failed confirmation does not create hidden link");
            verified.Ready=false;Need(await Error(async()=>{await Service().Authorize(customer.Id,0,"customer","Demo1234",default,"password");},"firebase_unavailable")==503,"unconfigured Firebase cannot fake a link");verified.Ready=true;
            var proof=await Grant(customer);Need(tickets.Read(proof).Actor==customer.Id,"password confirmation yields actor-bound protected proof");
            Need(!await db.Set<FirebaseIdentity>().AnyAsync(l=>l.UserId==customer.Id),"cancelling Google after password confirmation changes no identity");
            Need(await Error(async()=>{await Service().Link(customer.Id,0,"customer",Input("tampered"),default);},"link_authorization_expired")==409,"tampered proof rejected");
            Need(await Error(async()=>{await Service().Link(other.Id,0,"customer",Input(proof),default);},"link_actor_mismatch")==403,"another SQL account cannot redeem stolen proof");
            var baseIdentity=verified.Identity;
            verified.Failure=new FirebaseLoginFailure(401,"firebase_invalid_token","Invalid test token");
            await Error(async()=>{await Service().Link(customer.Id,0,"customer",Input(proof),default);},"firebase_invalid_token");verified.Failure=null;
            verified.Identity=baseIdentity with{EmailVerified=false};Need(await Error(async()=>{await Service().Link(customer.Id,0,"customer",Input(proof),default);},"google_identity_invalid")==403,"unverified Google email rejected");
            verified.Identity=baseIdentity with{Provider="facebook.com"};await Error(async()=>{await Service().Link(customer.Id,0,"customer",Input(proof),default);},"google_identity_invalid");
            verified.Identity=baseIdentity with{ProjectId="wrong-project"};await Error(async()=>{await Service().Link(customer.Id,0,"customer",Input(proof),default);},"google_identity_invalid");
            foreach(var time in new long?[]{null,clock.Now.AddMinutes(-6).ToUnixTimeSeconds(),clock.Now.AddMinutes(2).ToUnixTimeSeconds()}){
                verified.Identity=baseIdentity with{AuthTimeSeconds=time};await Error(async()=>{await Service().Link(customer.Id,0,"customer",Input(proof),default);},"google_reauth_required");
            }
            verified.Identity=baseIdentity;
            var expired=await Grant(other);clock.Now=clock.Now.AddMinutes(6);verified.Identity=baseIdentity with{AuthTimeSeconds=clock.Now.ToUnixTimeSeconds()};
            await Error(async()=>{await Service().Link(other.Id,0,"customer",Input(expired),default);},"link_authorization_expired");
            clock.Now=clock.Now.AddMinutes(-6);verified.Identity=baseIdentity;
            db.ChangeTracker.Clear();db.Add(new VenueFavorite{UserId=customer.Id,VenueId=marker,CreatedAt=clock.Now});await db.SaveChangesAsync();
            var before=await db.Users.AsNoTracking().SingleAsync(u=>u.Id==customer.Id);var count=await db.Users.CountAsync();
            proof=await Grant(customer);var input=Input(proof);status=await Service().Link(customer.Id,0,"customer",input,default);db.ChangeTracker.Clear();
            Need(status.Linked&&status.Email==baseIdentity.Email&&!status.CanLink,"Google links to the existing SQL customer");
            var after=await db.Users.AsNoTracking().SingleAsync(u=>u.Id==customer.Id);
            Need(after.Id==before.Id&&after.Role==before.Role&&after.DisplayName==before.DisplayName&&after.Phone==before.Phone&&after.Email==before.Email&&after.PasswordHash==before.PasswordHash&&after.SecurityVersion==before.SecurityVersion&&after.RecoveryHash==before.RecoveryHash,"link preserves identity profile password role and security version");
            Need(await db.Users.CountAsync()==count&&await db.Set<VenueFavorite>().AnyAsync(f=>f.UserId==customer.Id&&f.VenueId==marker),"no second SQL user and related history remains attached");
            var response=JsonSerializer.Serialize(status);Need(!response.Contains(baseIdentity.Uid)&&!response.Contains(proof)&&!response.Contains("IdToken"),"status reveals no UID, ID token or confirmation proof");
            var action=await db.Set<FirebaseLinkAction>().SingleAsync(a=>a.Id==input.RequestId);Need(action.UserId==customer.Id&&action.Hash.Length==64,"journal records hash and actor without credentials");
            db.ChangeTracker.Clear();
            var accounts=new AccountController(db,hasher);
            var registerId=Guid.NewGuid();ids.Add(registerId);
            var register=await accounts.Register(new RegisterAccountRequest(registerId,"Khách thử",baseIdentity.Email,"Demo1234",new string('A',40),true),default);
            Need(register is ConflictObjectResult,"legacy registration cannot claim a linked verified Google email");
            db.ChangeTracker.Clear();var otherRow=await db.Users.AsNoTracking().SingleAsync(u=>u.Id==other.Id);
            accounts.ControllerContext=new ControllerContext{HttpContext=new DefaultHttpContext{User=new ClaimsPrincipal(new ClaimsIdentity(new[]{new Claim(ClaimTypes.NameIdentifier,other.Id.ToString()),new Claim("auth_version","0")},"test"))}};
            var profile=await accounts.UpdateProfile(new ProfileRequest(Convert.ToBase64String(otherRow.Revision),otherRow.DisplayName,otherRow.Phone,baseIdentity.Email,null),default);
            Need(profile is ConflictObjectResult,"profile edits cannot claim another account's linked Google email");
            db.ChangeTracker.Clear();await Service().Link(customer.Id,0,"customer",input,default);
            Need(await db.Set<FirebaseLinkAction>().CountAsync(a=>a.Id==input.RequestId)==1&&await db.Set<FirebaseIdentity>().CountAsync(l=>l.UserId==customer.Id)==1,"same UUID safely replays committed link once");
            var second=new Verifier{Identity=baseIdentity with{Uid=marker+"-second",Email="second."+Guid.NewGuid()+"@example.invalid"}};
            db.ChangeTracker.Clear();await Error(async()=>{await Service(v:second).Link(customer.Id,0,"customer",input,default);},"request_conflict");
            await Error(async()=>{await Service(v:second).Link(customer.Id,0,"customer",Input(proof),default);},"already_linked");
            await Error(async()=>{await Service().Authorize(customer.Id,0,"customer","Demo1234",default,"password");},"already_linked");
            var otherProof=await Grant(other);await Error(async()=>{await Service().Link(other.Id,0,"customer",Input(otherProof),default);},"google_in_use");
            verified.Identity=baseIdentity with{Uid=marker+"-same-email"};await Error(async()=>{await Service().Link(other.Id,0,"customer",Input(otherProof),default);},"google_email_conflict");
            await Error(async()=>{await new FirebaseAccountService(db,verified).Exchange(new("fake-token",true,"Khách mới","0987654321"),default);},"account_link_required");
            verified.Identity=baseIdentity with{Uid=marker+"-legacy-email",Email=owner.Email!};await Error(async()=>{await Service().Link(other.Id,0,"customer",Input(otherProof),default);},"google_email_conflict");
            foreach(var u in new[]{owner,admin,employee}){
                verified.Identity=baseIdentity with{Uid=marker+"-"+u.Role,Email=u.Role+"."+Guid.NewGuid()+"@example.invalid"};
                var grant=await Grant(u);db.ChangeTracker.Clear();await Service().Link(u.Id,0,u.Role,Input(grant),default);
                var login=await new FirebaseAccountService(db,verified).Exchange(new("fake-token"),default);
                Need(login.Id==u.Id&&login.Role==u.Role,"linked "+u.Role+" Google login retains original role and SQL identity");
            }
            verified.Identity=baseIdentity;
            var employeeProof=tickets.Issue(employee,"password").Token;
            await db.Users.Where(u=>u.Id==owner.Id).ExecuteUpdateAsync(s=>s.SetProperty(u=>u.Active,false));
            await Error(async()=>{await Service().Link(employee.Id,0,"employee",Input(employeeProof),default);},"session_expired");
            await db.Users.Where(u=>u.Id==owner.Id).ExecuteUpdateAsync(s=>s.SetProperty(u=>u.Active,true));
            var userProof=await Grant(other);await db.Users.Where(u=>u.Id==other.Id).ExecuteUpdateAsync(s=>s.SetProperty(u=>u.SecurityVersion,1));
            await Error(async()=>{await Service().Link(other.Id,0,"customer",Input(userProof),default);},"session_expired");
            await Error(async()=>{await Service().Link(other.Id,1,"customer",Input(userProof),default);},"link_actor_mismatch");
            await db.Users.Where(u=>u.Id==other.Id).ExecuteUpdateAsync(s=>s.SetProperty(u=>u.SecurityVersion,0).SetProperty(u=>u.Active,false));
            await Error(async()=>{await Service().Authorize(other.Id,0,"customer","Demo1234",default,"password");},"session_expired");
            await db.Users.Where(u=>u.Id==other.Id).ExecuteUpdateAsync(s=>s.SetProperty(u=>u.Active,true));
            var noPassword=await User();await db.Users.Where(u=>u.Id==noPassword.Id).ExecuteUpdateAsync(s=>s.SetProperty(u=>u.PasswordHash,""));db.ChangeTracker.Clear();
            Need(!(await Service().Status(noPassword.Id,0,"customer",default,"password")).CanLink,"account without local password cannot bypass confirmation");
            var timing=await Grant(other);verified.Evaluate=()=>{clock.Now=clock.Now.AddMinutes(6);return baseIdentity with{Uid=marker+"-timing",Email="timing@example.invalid",AuthTimeSeconds=clock.Now.ToUnixTimeSeconds()};};
            await Error(async()=>{await Service().Link(other.Id,0,"customer",Input(timing),default);},"link_authorization_expired");verified.Evaluate=null;clock.Now=clock.Now.AddMinutes(-6);
            var concurrent=await User();var sameProof=await Grant(concurrent);
            var options=new DbContextOptionsBuilder<SportMatchDbContext>().UseSqlServer(db.Database.GetConnectionString()).Options;
            async Task<int> Race(SportMatchDbContext context,string suffix){try{var v=new Verifier{Identity=baseIdentity with{Uid=marker+suffix,Email=suffix+Guid.NewGuid()+"@example.invalid"}};await Service(context,v).Link(concurrent.Id,0,"customer",Input(sameProof),default);return 200;}catch(FirebaseLoginFailure e){return e.Status;}}
            await using(var a=new SportMatchDbContext(options))await using(var b=new SportMatchDbContext(options)){
                var results=await Task.WhenAll(Race(a,"-race1"),Race(b,"-race2"));Need(results.Count(v=>v==200)==1&&results.Count(v=>v==409)==1,"two concurrent Google choices cannot replace each other's link");
            }
            Need(await db.Set<FirebaseIdentity>().CountAsync(l=>l.UserId==concurrent.Id)==1,"SQL uniqueness retains one Google per account");
            var raceA=await User();var raceB=await User();var proofA=await Grant(raceA);var proofB=await Grant(raceB);
            async Task<int> RaceOwner(SportMatchDbContext context,ApiUser user,string token){try{var v=new Verifier{Identity=baseIdentity with{Uid=marker+"-shared",Email="shared."+Guid.NewGuid()+"@example.invalid"}};await Service(context,v).Link(user.Id,0,"customer",Input(token),default);return 200;}catch(FirebaseLoginFailure e){return e.Status;}}
            await using(var a=new SportMatchDbContext(options))await using(var b=new SportMatchDbContext(options)){
                var results=await Task.WhenAll(RaceOwner(a,raceA,proofA),RaceOwner(b,raceB,proofB));Need(results.Count(v=>v==200)==1&&results.Count(v=>v==409)==1,"same Google UID cannot be linked concurrently to two SQL accounts");
            }
            var googleUser=await User();var bothUid=marker+"-both";
            db.Add(new FirebaseIdentity{ProjectId=verified.ProjectId,Uid=bothUid,UserId=googleUser.Id,Provider="google.com",VerifiedEmail="both."+Guid.NewGuid()+"@example.invalid",LinkedAt=clock.Now});await db.SaveChangesAsync();
            var bothGrant=await Grant(googleUser);
            verified.Identity=baseIdentity with{Uid=bothUid,Email=(await db.Set<FirebaseIdentity>().SingleAsync(i=>i.Uid==bothUid)).VerifiedEmail!};
            var bothResult=await Service().Link(googleUser.Id,0,"customer",Input(bothGrant),default);
            Need(bothResult.Linked,"existing Google UID gains verified password without creating another identity");
            var googleStatus=await Service().Status(googleUser.Id,0,"customer",default);
            Need(googleStatus.Linked&&googleStatus.GoogleLinked,"adding password preserves existing Google login");
            var both=await db.Set<FirebaseIdentity>().SingleAsync(i=>i.UserId==googleUser.Id);
            Need(both.PasswordEnabled&&both.Provider=="google.com","Google and password markers coexist on same UID");
            var modeUser=await User();var modeProof=tickets.Issue(modeUser).Token;
            await Error(async()=>{await Service().Link(modeUser.Id,0,"customer",Input(modeProof),default);},"link_actor_mismatch");
            Console.WriteLine($"Completed {checks} Email migration SQL/security checks. No real Google account was accessed.");
        }finally{
            db.ChangeTracker.Clear();var all=ids.ToArray();
            await db.Set<FirebaseLinkAction>().Where(a=>all.Contains(a.UserId)).ExecuteDeleteAsync();await db.Set<FirebaseIdentity>().Where(l=>all.Contains(l.UserId)).ExecuteDeleteAsync();
            await db.Set<VenueFavorite>().Where(f=>all.Contains(f.UserId)).ExecuteDeleteAsync();
            await db.Set<LiveChange>().Where(l=>l.UserId!=null&&all.Contains(l.UserId.Value)).ExecuteDeleteAsync();await db.Set<UserNotice>().Where(n=>all.Contains(n.RecipientId)).ExecuteDeleteAsync();
            await db.StaffProfiles.Where(s=>all.Contains(s.UserId)).ExecuteDeleteAsync();await db.Users.Where(u=>all.Contains(u.Id)).ExecuteDeleteAsync();
        }
    }
}
