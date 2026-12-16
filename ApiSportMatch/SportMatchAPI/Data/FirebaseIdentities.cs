using Microsoft.EntityFrameworkCore;
namespace SportMatchAPI.Data;

public sealed class FirebaseIdentity {
    public string ProjectId {get;set;}="";
    public string Uid {get;set;}="";
    public Guid UserId {get;set;}
    public string Provider {get;set;}="google.com";
    public bool PasswordEnabled {get;set;}
    public string? VerifiedEmail {get;set;}
    public DateTimeOffset LinkedAt {get;set;}
}
public static class FirebaseIdentityModels {
    public static void Configure(ModelBuilder m){
        m.Entity<FirebaseLinkAction>(e=>{e.HasKey(x=>x.Id);e.Property(x=>x.Hash).HasMaxLength(64);e.HasIndex(x=>new{x.UserId,x.CreatedAt});e.HasOne<ApiUser>().WithMany().HasForeignKey(x=>x.UserId).OnDelete(DeleteBehavior.Restrict);});
        m.Entity<FirebaseIdentity>(e=>{
            e.HasKey(x=>new{x.ProjectId,x.Uid});
            e.Property(x=>x.ProjectId).HasMaxLength(64).UseCollation("Latin1_General_100_BIN2");
            e.Property(x=>x.Uid).HasMaxLength(128).UseCollation("Latin1_General_100_BIN2");
            e.Property(x=>x.VerifiedEmail).HasMaxLength(160);
            e.HasIndex(x=>new{x.ProjectId,x.VerifiedEmail}).IsUnique().HasFilter("[VerifiedEmail] IS NOT NULL");
            e.Property(x=>x.Provider).HasMaxLength(32);
            e.HasIndex(x=>new{x.UserId,x.ProjectId}).IsUnique();
            e.HasOne<ApiUser>().WithMany().HasForeignKey(x=>x.UserId).OnDelete(DeleteBehavior.Restrict);
        });
    }
}
