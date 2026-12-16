using Microsoft.EntityFrameworkCore;
namespace SportMatchAPI.Data;

public sealed class EngagementReview
{
    public Guid Id { get; set; }
    public DateTimeOffset UpdatedAt { get; set; }
    public Guid BookingId { get; set; }
    public Guid AuthorId { get; set; }
    public string VenueId { get; set; } = "";
    public int Stars { get; set; }
    public string Message { get; set; } = "";
    public bool Hidden { get; set; }
    public string Reason { get; set; } = "";
    public DateTimeOffset CreatedAt { get; set; }
    public byte[] Revision { get; set; } = [];
}
public sealed class CommunityGroup
{
    public string Id { get; set; } = "";
    public Guid OwnerId { get; set; }
    public string Name { get; set; } = "";
    public string Description { get; set; } = "";
    public bool RequiresApproval { get; set; }
    public int Capacity { get; set; }
    public string State { get; set; } = "pending";
    public string Reason { get; set; } = "";
    public DateTimeOffset CreatedAt { get; set; }
    public DateTimeOffset UpdatedAt { get; set; }
    public byte[] Revision { get; set; } = [];
}
public sealed class CommunityMember
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public string State { get; set; } = "approved";
    public byte[] Revision { get; set; } = [];
    public string GroupId { get; set; } = "";
    public Guid UserId { get; set; }
    public DateTimeOffset JoinedAt { get; set; }
}
public sealed class CommunityPost
{
    public Guid Id { get; set; }
    public Guid AuthorId { get; set; }
    public string GroupId { get; set; } = "public";
    public string Message { get; set; } = "";
    public bool Hidden { get; set; }
    public bool Deleted { get; set; }
    public string Reason { get; set; } = "";
    public DateTimeOffset CreatedAt { get; set; }
    public DateTimeOffset UpdatedAt { get; set; }
    public byte[] Revision { get; set; } = [];
}
public sealed class SupportTicket
{
    public Guid Id { get; set; }
    public Guid CreatorId { get; set; }
    public string Subject { get; set; } = "";
    public string Message { get; set; } = "";
    public string ReferenceKind { get; set; } = "none";
    public Guid? ReferenceId { get; set; }
    public string StateNote { get; set; } = "";
    public bool Closed { get; set; }
    public DateTimeOffset CreatedAt { get; set; }
    public DateTimeOffset UpdatedAt { get; set; }
    public byte[] Revision { get; set; } = [];
}
public sealed class SupportMessage
{
    public Guid Id { get; set; }
    public Guid TicketId { get; set; }
    public Guid AuthorId { get; set; }
    public string Message { get; set; } = "";
    public DateTimeOffset CreatedAt { get; set; }
}
// Immutable successful-action journal. Request UUID is global across engagement routes/actors.
public sealed class EngagementAction
{
    public Guid Id { get; set; }
    public Guid ActorId { get; set; }
    public string Operation { get; set; } = "";
    public string Target { get; set; } = "";
    public string Hash { get; set; } = "";
    public string RequestJson { get; set; } = "";
    public string ResponseJson { get; set; } = "";
    public DateTimeOffset CreatedAt { get; set; }
}
public static class EngagementModels
{
    public static void Configure(ModelBuilder m)
    {
        m.Entity<EngagementReview>(e => {
            e.HasKey(x=>x.Id); e.Property(x=>x.VenueId).HasMaxLength(80); e.Property(x=>x.Message).HasMaxLength(1000); e.Property(x=>x.Reason).HasMaxLength(300); e.Property(x=>x.Revision).IsRowVersion();
            e.HasIndex(x=>x.BookingId).IsUnique(); e.HasIndex(x=>new{x.VenueId,x.Hidden,x.CreatedAt,x.Id}); e.HasIndex(x=>new{x.AuthorId,x.CreatedAt,x.Id});
            e.HasOne<Booking>().WithMany().HasForeignKey(x=>x.BookingId).OnDelete(DeleteBehavior.Restrict); e.HasOne<ApiUser>().WithMany().HasForeignKey(x=>x.AuthorId).OnDelete(DeleteBehavior.Restrict); e.HasOne<Venue>().WithMany().HasForeignKey(x=>x.VenueId).OnDelete(DeleteBehavior.Restrict);
            e.ToTable(t=>t.HasCheckConstraint("CK_EngagementReview_Values","[Stars] BETWEEN 1 AND 5 AND LEN([Message]) BETWEEN 10 AND 1000 AND ([Hidden]=0 OR LEN([Reason]) BETWEEN 5 AND 300)"));
        });
        m.Entity<CommunityGroup>(e=>{
            e.HasKey(x=>x.Id); e.Property(x=>x.Id).HasMaxLength(80); e.Property(x=>x.Name).HasMaxLength(80); e.Property(x=>x.Description).HasMaxLength(1000); e.Property(x=>x.State).HasMaxLength(16); e.Property(x=>x.Reason).HasMaxLength(300); e.Property(x=>x.Revision).IsRowVersion();
            e.HasOne<ApiUser>().WithMany().HasForeignKey(x=>x.OwnerId).OnDelete(DeleteBehavior.Restrict); e.HasIndex(x=>new{x.State,x.CreatedAt,x.Id});
            e.ToTable(t=>t.HasCheckConstraint("CK_CommunityGroup_Values","[Capacity] BETWEEN 2 AND 500 AND LEN([Name]) BETWEEN 1 AND 80 AND LEN([Description]) BETWEEN 10 AND 1000 AND [State] IN ('pending','approved','suspended','rejected')"));
        });
        m.Entity<CommunityMember>(e=>{e.HasKey(x=>new{x.GroupId,x.UserId});e.HasIndex(x=>x.Id).IsUnique();e.Property(x=>x.Id).HasDefaultValueSql("NEWID()");e.Property(x=>x.Revision).IsRowVersion();e.Property(x=>x.State).HasMaxLength(16).HasDefaultValue("approved");e.ToTable(t=>t.HasCheckConstraint("CK_CommunityMember_State","[State] IN ('pending','approved')"));e.HasIndex(x=>new{x.UserId,x.GroupId}); e.Property(x=>x.GroupId).HasMaxLength(80); e.HasOne<CommunityGroup>().WithMany().HasForeignKey(x=>x.GroupId).OnDelete(DeleteBehavior.Restrict); e.HasOne<ApiUser>().WithMany().HasForeignKey(x=>x.UserId).OnDelete(DeleteBehavior.Restrict);});
        m.Entity<CommunityPost>(e=>{
            e.HasKey(x=>x.Id);e.Property(x=>x.GroupId).HasMaxLength(80);e.Property(x=>x.Message).HasMaxLength(1000);e.Property(x=>x.Reason).HasMaxLength(300);e.Property(x=>x.Revision).IsRowVersion();e.HasOne<ApiUser>().WithMany().HasForeignKey(x=>x.AuthorId).OnDelete(DeleteBehavior.Restrict);
            e.HasOne<CommunityGroup>().WithMany().HasForeignKey(x=>x.GroupId).OnDelete(DeleteBehavior.Restrict);
            e.HasIndex(x=>new{x.GroupId,x.Hidden,x.Deleted,x.CreatedAt,x.Id});e.HasIndex(x=>new{x.AuthorId,x.CreatedAt,x.Id});
            e.ToTable(t=>t.HasCheckConstraint("CK_CommunityPost_Message","LEN([Message]) BETWEEN 10 AND 1000 AND ([Hidden]=0 OR LEN([Reason]) BETWEEN 5 AND 300)"));
        });
        m.Entity<SupportTicket>(e=>{
            e.HasKey(x=>x.Id);e.Property(x=>x.StateNote).HasMaxLength(300);e.Property(x=>x.Subject).HasMaxLength(80);e.Property(x=>x.Message).HasMaxLength(1000);e.Property(x=>x.ReferenceKind).HasMaxLength(16);e.Property(x=>x.Revision).IsRowVersion(); e.HasOne<ApiUser>().WithMany().HasForeignKey(x=>x.CreatorId).OnDelete(DeleteBehavior.Restrict);e.HasIndex(x=>new{x.CreatorId,x.Closed,x.CreatedAt,x.Id});e.HasIndex(x=>new{x.Closed,x.CreatedAt,x.Id});
            e.ToTable(t=>t.HasCheckConstraint("CK_SupportTicket_Values","LEN([Subject]) BETWEEN 1 AND 80 AND LEN([Message]) BETWEEN 10 AND 1000 AND (([ReferenceKind]='none' AND [ReferenceId] IS NULL) OR ([ReferenceKind] IN ('booking','social','tournament') AND [ReferenceId] IS NOT NULL AND [ReferenceId]<>'00000000-0000-0000-0000-000000000000'))"));
        });
        m.Entity<SupportMessage>(e=>{e.HasKey(x=>x.Id);e.Property(x=>x.Message).HasMaxLength(2000);e.HasOne<SupportTicket>().WithMany().HasForeignKey(x=>x.TicketId).OnDelete(DeleteBehavior.Restrict);e.HasOne<ApiUser>().WithMany().HasForeignKey(x=>x.AuthorId).OnDelete(DeleteBehavior.Restrict);e.HasIndex(x=>new{x.TicketId,x.CreatedAt,x.Id});e.ToTable(t=>t.HasCheckConstraint("CK_SupportMessage_Length","LEN([Message]) BETWEEN 1 AND 2000"));});
        m.Entity<EngagementAction>(e=>{e.HasKey(x=>x.Id);e.Property(x=>x.Operation).HasMaxLength(80);e.Property(x=>x.Target).HasMaxLength(80);e.Property(x=>x.Hash).HasMaxLength(64);e.HasOne<ApiUser>().WithMany().HasForeignKey(x=>x.ActorId).OnDelete(DeleteBehavior.Restrict);e.HasIndex(x=>new{x.ActorId,x.CreatedAt,x.Id});});
    }
}




