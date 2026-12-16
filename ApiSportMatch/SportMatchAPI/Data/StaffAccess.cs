using Microsoft.EntityFrameworkCore;
namespace SportMatchAPI.Data;

public static class StaffAccess
{
    public static readonly string[] Permissions = ["schedule", "attendance", "onsite", "refund", "reports"];
    public static IQueryable<string> Venues(SportMatchDbContext db, Guid user, string permission) =>
        from s in db.StaffProfiles
        join scope in db.StaffVenues on s.UserId equals scope.UserId
        join employee in db.Users on s.UserId equals employee.Id
        join owner in db.Users on s.OwnerId equals owner.Id
        where s.UserId == user && employee.Active && owner.Active && employee.Role == "employee" &&
            s.Schedule && (permission == "schedule" || permission == "attendance" && s.Attendance || permission == "onsite" && s.Onsite || permission == "refund" && s.Refund || permission == "reports" && s.Reports)
        select scope.VenueId;
    public static Task LockAsync(SportMatchDbContext db, Guid user, CancellationToken ct) =>
        db.Database.ExecuteSqlInterpolatedAsync($"DECLARE @r int; EXEC @r=sys.sp_getapplock @Resource={"SportMatch:employee:" + user}, @LockMode='Exclusive', @LockOwner='Transaction', @LockTimeout=10000; IF @r<0 THROW 51002,'Employee access busy. Retry.',1;", ct);
    public static string[] Granted(StaffProfile s) => Permissions.Where(p => p switch { "schedule" => s.Schedule, "attendance" => s.Attendance, "onsite" => s.Onsite, "refund" => s.Refund, _ => s.Reports }).ToArray();
}
