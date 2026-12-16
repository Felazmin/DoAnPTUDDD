using System.Security.Claims;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
namespace SportMatchAPI.Data;

public static class FirebaseAccountSqlTests {
    sealed class Verifier:IFirebaseIdentityVerifier {
        public bool Ready=>true;public string ProjectId=>"sportmatch-sql-tests";
        public required VerifiedFirebaseIdentity Identity;public FirebaseLoginFailure? Failure;public int Calls;
        public Task<VerifiedFirebaseIdentity> Verify(string token,CancellationToken ct){Calls++;if(Failure!=null)throw Failure;return Task.FromResult(Identity);}
    }
    public static async Task Run(SportMatchDbContext db){
        int checks=0;void Need(bool ok,string label){if(!ok)throw new InvalidOperationException("FAIL "+label);Console.WriteLine("PASS "+label);checks++;}
        var sdkClaims=Newtonsoft.Json.JsonConvert.DeserializeObject<Dictionary<string,object>>("{\"email\":\"google@example.invalid\",\"email_verified\":true,\"name\":\"Minh Phát\",\"firebase\":{\"sign_in_provider\":\"google.com\",\"identities\":{\"google.com\":[\"123\"]}}}")!;
        var decoded=FirebaseIdentityVerifier.ReadVerifiedClaims("sdk-project","sdk-uid",sdkClaims);
        Need(decoded.Provider=="google.com"&&decoded.EmailVerified&&decoded.Email=="google@example.invalid","Admin SDK Newtonsoft nested claims preserve Google provider and verified email");
        var marker="fbtest-"+Guid.NewGuid().ToString("N");var users=new List<Guid>();
        var verified=new Verifier{Identity=new("sportmatch-sql-tests",marker,"fb."+Guid.NewGuid()+"@example.invalid",true,"google.com","Nguyễn Minh Phát")};
        FirebaseAccountService Service()=>new(db,verified);
        async Task<int> Failure(FirebaseLoginInput input,string? code=null){db.ChangeTracker.Clear();try{await Service().Exchange(input,default);throw new InvalidOperationException("Expected Firebase failure");}catch(FirebaseLoginFailure e){if(code!=null)Need(e.Code==code,"failure code "+code);return e.Status;}}
        async Task<string> Phone(){string phone;do{phone="090"+Random.Shared.Next(1000000,9999999);}while(await db.Users.AnyAsync(u=>u.Phone==phone||u.Identifier==phone));return phone;}
        async Task<ApiUser> Existing(string role){var u=new ApiUser{Id=Guid.NewGuid(),Identifier=marker+"-"+role+"@example.invalid",Email=marker+"-"+role+"@example.invalid",DisplayName="Tài khoản kiểm thử "+role,PasswordHash="",Role=role,RegisteredAt=DateTimeOffset.UtcNow};users.Add(u.Id);db.Add(u);await db.SaveChangesAsync();db.ChangeTracker.Clear();return u;}
        try {
            Need(await Failure(new(null))==400&&verified.Calls==0,"missing token rejected before verifier");
            Need(await Failure(new(new string('x',16385)))==400&&verified.Calls==0,"oversized token rejected before verifier");
            verified.Failure=new(401,"firebase_invalid_token","invalid");Need(await Failure(new("invalid"))==401,"invalid/revoked token never falls back to SQL credentials");verified.Failure=null;
            var initial=verified.Identity;
            verified.Identity=initial with{ProjectId="wrong-project"};Need(await Failure(new("token"))==401,"wrong Firebase project rejected");
            verified.Identity=initial with{Provider="facebook.com"};Need(await Failure(new("token"))==400,"unsupported provider remains rejected");
            verified.Identity=initial with{EmailVerified=false};Need(await Failure(new("token"))==403,"unverified Google email rejected");
            verified.Identity=initial with{Provider="password",EmailVerified=false};
            Need(await Failure(new("token"),"email_unverified")==403,"password login requires verified email before SQL session");
            verified.Identity=initial with{Provider="password",Uid=marker+"-password",Email="password."+Guid.NewGuid()+"@example.invalid"};
            var passwordUser=await Service().Exchange(new("token",true,"Khách Email",await Phone()),default);users.Add(passwordUser.Id);
            Need(passwordUser.Role=="customer"&&passwordUser.PasswordHash=="","Firebase password creates customer without persisting password in SQL");
            db.ChangeTracker.Clear();
            var replayPassword=await Service().Exchange(new("token"),default);
            Need(replayPassword.Id==passwordUser.Id,"verified password replay uses same SQL account");
            verified.Identity=initial with{Provider="password",Uid=marker+"-collision",Email=passwordUser.Email!};
            Need(await Failure(new("token"),"account_link_required")==409,"password identity cannot auto-merge email collision");
            verified.Identity=initial;
            Need(await Failure(new("token"),"profile_required")==409,"new account requires onboarding consent");
            Need(!await db.Set<FirebaseIdentity>().AnyAsync(l=>l.Uid==marker),"cancelled onboarding leaves no SQL identity");
            Need(await Failure(new("token",true,"A","123"))==400,"invalid profile rejected");
            var input=new FirebaseLoginInput("token",true,"Lê Minh Phát",await Phone());
            var user=await Service().Exchange(input,default);users.Add(user.Id);db.ChangeTracker.Clear();
            Need(user.Role=="customer"&&user.Active,"public Google signup always creates active customer");
            Need(user.Email==initial.Email&&user.Identifier==initial.Email,"email comes from verified identity, not profile input");
            Need(user.Phone==input.Phone&&user.DisplayName==input.Name,"valid contact profile stored atomically");
            Need(await db.Set<FirebaseIdentity>().CountAsync(l=>l.ProjectId==verified.ProjectId&&l.Uid==marker)==1,"one Firebase UID maps to one SQL user");
            Need(new PasswordHasher<ApiUser>().VerifyHashedPassword(user,user.PasswordHash,"Demo1234")==PasswordVerificationResult.Failed,"Google-only user has no usable local password");
            var login=await Service().Exchange(new("token"),default);Need(login.Id==user.Id,"repeat Google login returns same SQL identity without onboarding");db.ChangeTracker.Clear();
            var replay=await Service().Exchange(input,default);Need(replay.Id==user.Id,"lost signup response can safely retry without duplicate customer");
            verified.Identity=initial with{Name="Tên Google đã đổi",Email="changed."+Guid.NewGuid()+"@example.invalid"};db.ChangeTracker.Clear();var unchanged=await Service().Exchange(new("token",true,"Tên khác","0900000000"),default);
            Need(unchanged.Email==initial.Email&&unchanged.Phone==input.Phone&&unchanged.DisplayName==input.Name,"existing SQL profile is never overwritten by Google claims or repeat signup body");
            await db.Users.Where(u=>u.Id==user.Id).ExecuteUpdateAsync(s=>s.SetProperty(u=>u.Active,false));Need(await Failure(new("token"))==401,"locked linked SQL account denied");await db.Users.Where(u=>u.Id==user.Id).ExecuteUpdateAsync(s=>s.SetProperty(u=>u.Active,true));
            verified.Identity=initial with{Uid=marker+"-another-uid"};Need(await Failure(input,"account_link_required")==409,"same email with different UID never auto-links an existing customer");
            var legacy=await Existing("customer");verified.Identity=initial with{Uid=marker+"-legacy",Email=legacy.Email!};Need(await Failure(input,"account_link_required")==409,"legacy SQL account requires explicit future linking");
            Need(!await db.Set<FirebaseIdentity>().AnyAsync(l=>l.UserId==legacy.Id),"email collision creates no hidden identity link");
            verified.Identity=initial with{Uid=marker+"-phone",Email="new."+Guid.NewGuid()+"@example.invalid"};Need(await Failure(input,"contact_in_use")==409,"phone identity collision cannot create a duplicate account");
            var owner=await Existing("owner");var admin=await Existing("admin");var employee=await Existing("employee");
            db.Add(new StaffProfile{UserId=employee.Id,OwnerId=owner.Id,Schedule=true,Attendance=true});await db.SaveChangesAsync();
            foreach(var u in new[]{owner,admin,employee}){
                db.ChangeTracker.Clear();var uid=marker+"-"+u.Role;db.Add(new FirebaseIdentity{ProjectId=verified.ProjectId,Uid=uid,UserId=u.Id,Provider="google.com",LinkedAt=DateTimeOffset.UtcNow});await db.SaveChangesAsync();
                verified.Identity=initial with{Uid=uid};db.ChangeTracker.Clear();var mapped=await Service().Exchange(new("token"),default);
                var principal=FirebaseAccountService.Principal(mapped);
                Need(mapped.Id==u.Id&&principal.FindFirstValue(ClaimTypes.Role)==u.Role,"linked "+u.Role+" role comes only from SQL");
                Need(principal.FindFirstValue(ClaimTypes.NameIdentifier)==u.Id.ToString()&&principal.FindFirstValue("auth_version")==u.SecurityVersion.ToString(),"session uses SQL identity/security version for "+u.Role);
            }
            await db.Users.Where(u=>u.Id==owner.Id).ExecuteUpdateAsync(s=>s.SetProperty(u=>u.Active,false));Need(await Failure(new("token"))==401,"employee login denied while employer locked");await db.Users.Where(u=>u.Id==owner.Id).ExecuteUpdateAsync(s=>s.SetProperty(u=>u.Active,true));
            var concurrentUid=marker+"-concurrent";verified.Identity=initial with{Uid=concurrentUid,Email="concurrent."+Guid.NewGuid()+"@example.invalid"};
            var concurrentInput=input with{Phone=await Phone()};
            var options=new DbContextOptionsBuilder<SportMatchDbContext>().UseSqlServer(db.Database.GetConnectionString()).Options;
            await using(var a=new SportMatchDbContext(options))await using(var b=new SportMatchDbContext(options)){
                var results=await Task.WhenAll(new FirebaseAccountService(a,verified).Exchange(concurrentInput,default),new FirebaseAccountService(b,verified).Exchange(concurrentInput,default));users.AddRange(results.Select(u=>u.Id));
                Need(results[0].Id==results[1].Id,"concurrent first login creates one customer");
            }
            Need(await db.Set<FirebaseIdentity>().CountAsync(l=>l.Uid==concurrentUid)==1,"unique UID remains intact after concurrent signup");
            var caseUid=marker+"CaseSensitive";verified.Identity=initial with{Uid=caseUid,Email="caseA."+Guid.NewGuid()+"@example.invalid"};db.ChangeTracker.Clear();var caseA=await Service().Exchange(input with{Phone=await Phone()},default);users.Add(caseA.Id);
            verified.Identity=initial with{Uid=caseUid.ToLowerInvariant(),Email="caseB."+Guid.NewGuid()+"@example.invalid"};db.ChangeTracker.Clear();var caseB=await Service().Exchange(input with{Phone=await Phone()},default);users.Add(caseB.Id);
            Need(caseA.Id!=caseB.Id,"Firebase UIDs remain case-sensitive in SQL");
            verified.Failure=new(503,"firebase_unavailable","offline");Need(await Failure(new("token"))==503,"provider outage returns unavailable rather than SQL fallback");
            Console.WriteLine($"Completed {checks} Firebase identity SQL checks. Real Google chooser is not exercised by this fixture.");
        } finally {
            db.ChangeTracker.Clear();var all=users.Distinct().ToArray();
            await db.Set<PushDelivery>().Where(j=>all.Contains(j.UserId)).ExecuteDeleteAsync();await db.Set<PushDevice>().Where(d=>all.Contains(d.UserId)).ExecuteDeleteAsync();await db.Set<PushPreference>().Where(p=>all.Contains(p.UserId)).ExecuteDeleteAsync();
            await db.Set<FirebaseIdentity>().Where(l=>all.Contains(l.UserId)||l.Uid.StartsWith(marker)).ExecuteDeleteAsync();
            await db.Set<LiveChange>().Where(l=>l.UserId!=null&&all.Contains(l.UserId.Value)).ExecuteDeleteAsync();await db.Set<UserNotice>().Where(n=>all.Contains(n.RecipientId)).ExecuteDeleteAsync();
            await db.StaffProfiles.Where(s=>all.Contains(s.UserId)).ExecuteDeleteAsync();await db.Users.Where(u=>all.Contains(u.Id)).ExecuteDeleteAsync();
        }
    }
}
