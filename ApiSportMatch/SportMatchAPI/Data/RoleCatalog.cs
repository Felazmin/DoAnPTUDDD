using Microsoft.EntityFrameworkCore;
namespace SportMatchAPI.Data;

public sealed class ManagedCourtType
{
    public Guid Id { get; set; }
    public Guid OwnerId { get; set; }
    public string Name { get; set; } = "";
    public string NormalizedName { get; set; } = "";
    public string Sport { get; set; } = "";
    public string Description { get; set; } = "";
    public string State { get; set; } = "draft";
    public string Reason { get; set; } = "";
    public DateTimeOffset CreatedAt { get; set; }
    public DateTimeOffset UpdatedAt { get; set; }
    public byte[] Revision { get; set; } = [];
}
public static class RoleCatalog
{
    public static readonly string[] Sports = ["Cầu lông", "Pickleball", "Bóng đá", "Bóng rổ", "Quần vợt", "Đa năng", "Bóng bàn", "Bóng đá trong nhà"];
    public static void Configure(ModelBuilder model)
    {
        model.Entity<ManagedCourtType>(e => {
            e.HasKey(x => x.Id);
            e.Property(x => x.Name).HasMaxLength(80);
            e.Property(x => x.NormalizedName).HasMaxLength(80);
            e.Property(x => x.Sport).HasMaxLength(40);
            e.Property(x => x.Description).HasMaxLength(1000);
            e.Property(x => x.State).HasMaxLength(16);
            e.Property(x => x.Reason).HasMaxLength(300);
            e.Property(x => x.Revision).IsRowVersion();
            e.HasIndex(x => new { x.Sport, x.NormalizedName }).IsUnique();
            e.HasIndex(x => new { x.OwnerId, x.State, x.UpdatedAt });
            e.HasOne<ApiUser>().WithMany().HasForeignKey(x => x.OwnerId).OnDelete(DeleteBehavior.Restrict);
            e.ToTable(t => t.HasCheckConstraint("CK_ManagedCourtType_State", "[State] IN ('draft','pending','approved','rejected','supplement','suspended') AND LEN([Name]) BETWEEN 3 AND 80 AND LEN([Description]) BETWEEN 5 AND 1000"));
        });
    }
}
