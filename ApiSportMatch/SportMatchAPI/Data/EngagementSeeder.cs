using Microsoft.EntityFrameworkCore;
namespace SportMatchAPI.Data;

public static class EngagementSeeder
{
    // Existing demo actors only; never create users or change their credentials.
    public static async Task SeedAsync(SportMatchDbContext db)
    {
        var owner=await db.Users.SingleOrDefaultAsync(u=>u.Identifier=="demo@nvh.vn"&&u.Active&&u.Role=="customer");
        if(owner is null)throw new InvalidOperationException("Existing active demo customer required.");
        await using var tx=await db.Database.BeginTransactionAsync();
        await db.Database.ExecuteSqlRawAsync("DECLARE @r int; EXEC @r=sys.sp_getapplock @Resource='SportMatch:engagement:seed',@LockMode='Exclusive',@LockOwner='Transaction'; IF @r<0 THROW 51007,'Seed busy.',1;");
        foreach(var spec in new[]{("public","Cộng đồng SportMatch","Không gian chia sẻ kinh nghiệm chơi thể thao và tìm bạn cùng sân.",500),("badminton","Cầu lông kết nối","Cùng trao đổi kỹ thuật, chia sẻ kinh nghiệm và tìm bạn chơi cầu lông tại TP.HCM.",100),("morning","Thể thao buổi sáng","Rèn luyện mỗi sáng, chia sẻ lịch tập và động viên nhau giữ thói quen vận động.",50)})
        {
            if(await db.Set<CommunityGroup>().AnyAsync(g=>g.Id==spec.Item1))continue;
            var now=DateTimeOffset.UtcNow;db.Add(new CommunityGroup{Id=spec.Item1,OwnerId=owner.Id,Name=spec.Item2,Description=spec.Item3,Capacity=spec.Item4,State="approved",Reason="Nhóm cộng đồng dữ liệu trình bày.",CreatedAt=now,UpdatedAt=now});
            db.Add(new CommunityMember{GroupId=spec.Item1,UserId=owner.Id,JoinedAt=now});
        }
        await db.SaveChangesAsync();await tx.CommitAsync();
    }
}
