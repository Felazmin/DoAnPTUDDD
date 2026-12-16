using Microsoft.EntityFrameworkCore;
namespace SportMatchAPI.Data;

public sealed class TournamentMatch
{
    public Guid Id { get; set; }
    public Guid EventId { get; set; }
    public Guid First { get; set; }
    public Guid Second { get; set; }
    public DateTimeOffset Start { get; set; }
    public int CourtId { get; set; }
    public string State { get; set; } = "scheduled";
    public int? FirstScore { get; set; }
    public int? SecondScore { get; set; }
    public string Note { get; set; } = "";
    public string CreateHash { get; set; } = "";
    public byte[] Revision { get; set; } = [];
}
public sealed class TournamentMatchAction
{
    public Guid Id { get; set; }
    public Guid MatchId { get; set; }
    public Guid ActorId { get; set; }
    public string Kind { get; set; } = "";
    public string Hash { get; set; } = "";
    public string Note { get; set; } = "";
    public string BeforeJson { get; set; } = "";
    public string AfterJson { get; set; } = "";
    public DateTimeOffset CreatedAt { get; set; }
}
public static class TournamentMatchModels
{
    public static void Configure(ModelBuilder m)
    {
        m.Entity<TournamentMatch>(e=> {
            e.HasKey(x=>x.Id); e.Property(x=>x.State).HasMaxLength(16); e.Property(x=>x.Note).HasMaxLength(300); e.Property(x=>x.CreateHash).HasMaxLength(64); e.Property(x=>x.Revision).IsRowVersion();
            e.HasOne<TournamentEvent>().WithMany().HasForeignKey(x=>x.EventId).OnDelete(DeleteBehavior.Restrict);
            e.HasOne<TournamentOrder>().WithMany().HasForeignKey(x=>x.First).OnDelete(DeleteBehavior.Restrict);
            e.HasOne<TournamentOrder>().WithMany().HasForeignKey(x=>x.Second).OnDelete(DeleteBehavior.Restrict);
            e.HasOne<Court>().WithMany().HasForeignKey(x=>x.CourtId).OnDelete(DeleteBehavior.Restrict);
            e.HasIndex(x=>new {x.EventId,x.Start}); e.HasIndex(x=>new {x.CourtId,x.Start});
            e.ToTable(t=>t.HasCheckConstraint("CK_TournamentMatch_Values", "[First]<>[Second] AND [State] IN ('scheduled','completed','cancelled') AND (([State]='completed' AND [FirstScore] IS NOT NULL AND [SecondScore] IS NOT NULL AND [FirstScore] BETWEEN 0 AND 99 AND [SecondScore] BETWEEN 0 AND 99 AND [FirstScore]<>[SecondScore]) OR ([State]<>'completed' AND [FirstScore] IS NULL AND [SecondScore] IS NULL)) AND ([State]<>'cancelled' OR LEN([Note]) BETWEEN 5 AND 300)"));
        });
        m.Entity<TournamentMatchAction>(e=> {
            e.HasKey(x=>x.Id); e.Property(x=>x.Kind).HasMaxLength(20); e.Property(x=>x.Hash).HasMaxLength(64); e.Property(x=>x.Note).HasMaxLength(300); e.Property(x=>x.BeforeJson).HasMaxLength(2000); e.Property(x=>x.AfterJson).HasMaxLength(2000);
            e.HasOne<TournamentMatch>().WithMany().HasForeignKey(x=>x.MatchId).OnDelete(DeleteBehavior.Restrict);
            e.HasOne<ApiUser>().WithMany().HasForeignKey(x=>x.ActorId).OnDelete(DeleteBehavior.Restrict);
        });
    }
}
