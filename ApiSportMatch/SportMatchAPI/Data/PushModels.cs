using System.Security.Cryptography;
using System.Text;
using Microsoft.AspNetCore.DataProtection;
using Microsoft.EntityFrameworkCore;
namespace SportMatchAPI.Data;

public sealed class PushPreference {
    public Guid UserId {get;set;} public bool Enabled {get;set;} public byte[] Revision {get;set;}=[];
}
public sealed class PushDevice {
    public Guid? SessionId {get;set;}
    public Guid Id {get;set;} public Guid UserId {get;set;} public Guid BindingId {get;set;}
    public required string SecretHash {get;set;} public string? TokenHash {get;set;}
    public string TokenCipher {get;set;}=""; public int SecurityVersion {get;set;}
    public bool Active {get;set;} public DateTimeOffset UpdatedAt {get;set;}
}
public sealed class PushDelivery {
    public Guid Id {get;set;}=Guid.NewGuid(); public Guid NoticeId {get;set;} public Guid DeviceId {get;set;}
    public Guid UserId {get;set;} public Guid BindingId {get;set;}
    public string State {get;set;}="queued"; public int Attempts {get;set;}
    public DateTimeOffset ExpiresAt {get;set;} public DateTimeOffset NextAttempt {get;set;}
    public Guid? LeaseId {get;set;} public DateTimeOffset? LeaseUntil {get;set;}
    public DateTimeOffset? SentAt {get;set;} public string ErrorCode {get;set;}="";
}
public sealed class PushAction {
    public Guid Id {get;set;} public Guid ActorId {get;set;} public required string Hash {get;set;}
    public required string Operation {get;set;} public required string Response {get;set;}
}
public sealed class PushSecrets(IDataProtectionProvider protection) {
    readonly IDataProtector _protector=protection.CreateProtector("SportMatch.FcmToken.v1");
    public string Protect(string token)=>_protector.Protect(token);
    public string Open(string cipher)=>_protector.Unprotect(cipher);
    public static string TokenHash(string token)=>Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(token)));
    public static string? SecretHash(string? secret){
        if(secret?.Length!=64)return null;
        try{return Convert.ToHexString(SHA256.HashData(Convert.FromHexString(secret)));}catch(FormatException){return null;}
    }
    public static bool Matches(string hash,string? secret){var test=SecretHash(secret);return test!=null&&CryptographicOperations.FixedTimeEquals(Convert.FromHexString(hash),Convert.FromHexString(test));}
}
public static class PushModels {
    public static void Configure(ModelBuilder m){
        m.Entity<PushPreference>(e=>{e.HasKey(x=>x.UserId);e.Property(x=>x.Revision).IsRowVersion();e.HasOne<ApiUser>().WithMany().HasForeignKey(x=>x.UserId).OnDelete(DeleteBehavior.Restrict);});
        m.Entity<PushDevice>(e=>{e.HasKey(x=>x.Id);e.Property(x=>x.SecretHash).HasMaxLength(64);e.Property(x=>x.TokenHash).HasMaxLength(64);e.Property(x=>x.TokenCipher).HasMaxLength(10000);e.HasIndex(x=>x.TokenHash).IsUnique().HasFilter("[TokenHash] IS NOT NULL");e.HasIndex(x=>new{x.UserId,x.Active});e.HasOne<ApiUser>().WithMany().HasForeignKey(x=>x.UserId).OnDelete(DeleteBehavior.Restrict);});
        m.Entity<PushDelivery>(e=>{e.HasKey(x=>x.Id);e.Property(x=>x.State).HasMaxLength(16);e.Property(x=>x.ErrorCode).HasMaxLength(40);e.HasIndex(x=>new{x.NoticeId,x.DeviceId,x.BindingId}).IsUnique();e.HasIndex(x=>new{x.State,x.NextAttempt,x.LeaseUntil});e.HasOne<UserNotice>().WithMany().HasForeignKey(x=>x.NoticeId).OnDelete(DeleteBehavior.Restrict);e.HasOne<PushDevice>().WithMany().HasForeignKey(x=>x.DeviceId).OnDelete(DeleteBehavior.Restrict);});
        m.Entity<PushAction>(e=>{e.HasKey(x=>x.Id);e.Property(x=>x.Hash).HasMaxLength(64);e.Property(x=>x.Operation).HasMaxLength(40);e.HasOne<ApiUser>().WithMany().HasForeignKey(x=>x.ActorId).OnDelete(DeleteBehavior.Restrict);});
    }
    // Called inside the existing notice/domain transaction, not after an uncommitted SaveChanges.
    public static void Capture(SportMatchDbContext db){
        foreach(var notice in db.ChangeTracker.Entries<UserNotice>().Where(e=>e.State==EntityState.Added).Select(e=>e.Entity).ToArray()){
            if(notice.DeletedAt!=null||notice.ReadAt!=null||notice.CreatedAt.AddMinutes(10)<=DateTimeOffset.UtcNow)continue;
            var pref=db.Set<PushPreference>().Local.FirstOrDefault(p=>p.UserId==notice.RecipientId)??db.Set<PushPreference>().AsNoTracking().SingleOrDefault(p=>p.UserId==notice.RecipientId);
            if(pref?.Enabled!=true)continue;
            var devices=db.Set<PushDevice>().AsNoTracking().Where(d=>d.UserId==notice.RecipientId&&d.Active&&d.TokenHash!=null).ToArray();
            foreach(var device in devices){
                if(db.Set<PushDelivery>().Local.Any(j=>j.NoticeId==notice.Id&&j.DeviceId==device.Id&&j.BindingId==device.BindingId))continue;
                db.Add(new PushDelivery{NoticeId=notice.Id,DeviceId=device.Id,UserId=notice.RecipientId,BindingId=device.BindingId,ExpiresAt=notice.CreatedAt.AddMinutes(10),NextAttempt=DateTimeOffset.UtcNow});
            }
        }
    }
}
