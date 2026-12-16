using Microsoft.EntityFrameworkCore;
namespace SportMatchAPI.Data;
public static class RealtimeSqlTests {
    public static async Task Run(SportMatchDbContext db){
        int checks=0;void Need(bool ok,string label){if(!ok)throw new InvalidOperationException("FAIL "+label);Console.WriteLine("PASS "+label);checks++;}
        var staff=await(from s in db.StaffProfiles join u in db.Users on s.UserId equals u.Id join v in db.StaffVenues on s.UserId equals v.UserId where u.Active&&s.Schedule select new{s.UserId,s.OwnerId,v.VenueId}).FirstAsync();
        var first=Guid.NewGuid();var second=Guid.NewGuid();var action=Guid.NewGuid();var owned=new List<long>();
        StaffShift Shift(Guid id)=>new(){Id=id,UserId=staff.UserId,VenueId=staff.VenueId,Start=DateTimeOffset.UtcNow.AddDays(2),Hours=1,Note="[Kiểm thử bước 9] Giao dịch thông báo trực tiếp"};
        try {
            await using(var tx=await db.Database.BeginTransactionAsync()){
                db.Add(Shift(first));await db.SaveChangesAsync();
                var rows=db.ChangeTracker.Entries<LiveChange>().Select(e=>e.Entity).ToArray();owned.AddRange(rows.Select(e=>e.Id));
                Need(rows.Any(e=>e.UserId==staff.UserId&&e.Scope=="staff"),"shift mutation captures employee-scoped invalidation");
                Need(rows.Any(e=>e.UserId==staff.OwnerId&&e.Scope=="staff"),"shift mutation captures owner-scoped invalidation");
                Need(rows.Any(e=>e.UserId==staff.UserId&&e.Scope=="communication"),"domain notice and invalidation are recorded together");
                await tx.RollbackAsync();
            }
            db.ChangeTracker.Clear();
            Need(!await db.StaffShifts.AnyAsync(s=>s.Id==first),"outer rollback removes domain shift");
            Need(!await db.Set<UserNotice>().AnyAsync(n=>n.ReferenceId==first.ToString()),"outer rollback removes durable notification");
            Need(!await db.Set<LiveChange>().AnyAsync(e=>owned.Contains(e.Id)),"outer rollback removes every uncommitted SignalR hint");
            await using(var tx=await db.Database.BeginTransactionAsync()){
                db.Add(Shift(second));await db.SaveChangesAsync();owned.AddRange(db.ChangeTracker.Entries<LiveChange>().Select(e=>e.Entity.Id));await tx.CommitAsync();
            }
            db.ChangeTracker.Clear();
            Need(await db.StaffShifts.AnyAsync(s=>s.Id==second),"committed domain shift remains durable");
            Need(await db.Set<LiveChange>().AnyAsync(e=>owned.Contains(e.Id)&&e.UserId==staff.UserId&&e.Scope=="staff"),"committed hint remains available independently of app connection");
            var row=await db.StaffShifts.SingleAsync(s=>s.Id==second);
            var before=await db.Set<LiveChange>().Where(e=>e.UserId==staff.UserId&&e.Scope=="staff").MaxAsync(e=>(long?)e.Id)??0;
            db.Entry(row).Property(s=>s.Cancelled).IsModified=true;await db.SaveChangesAsync();
            Need(!await db.Set<LiveChange>().AnyAsync(e=>e.UserId==staff.UserId&&e.Scope=="staff"&&e.Id>before),"same-value forced SQL update never creates a fake change event");
            db.ChangeTracker.Clear();
            db.Add(new CommunicationAction{Id=action,ActorId=staff.UserId,Operation="notice.read-all",Hash=new string('0',64),Response="{}"});await db.SaveChangesAsync();
            var actionEvents=db.ChangeTracker.Entries<LiveChange>().Select(e=>e.Entity).ToArray();owned.AddRange(actionEvents.Select(e=>e.Id));
            Need(actionEvents.Any(e=>e.UserId==staff.UserId&&e.Scope=="communication"),"set-based notice read-all action also invalidates other devices");
            var user=await db.Users.AsNoTracking().SingleAsync(u=>u.Id==staff.UserId);
            Need(await LiveSessions.Valid(db,new(user.Id,user.Role,user.SecurityVersion,()=>{}),default),"current active connection credentials validate against SQL");
            Need(!await LiveSessions.Valid(db,new(user.Id,user.Role,user.SecurityVersion+1,()=>{}),default),"stale security version cannot retain persistent connection");
            Need(!await LiveSessions.Valid(db,new(user.Id,"admin",user.SecurityVersion,()=>{}),default),"role spoof cannot retain persistent connection");
            Console.WriteLine($"Completed {checks} realtime SQL checks.");
        } finally {
            db.ChangeTracker.Clear();await db.Set<LiveChange>().Where(e=>owned.Contains(e.Id)).ExecuteDeleteAsync();
            await db.Set<UserNotice>().Where(n=>n.ReferenceId==first.ToString()||n.ReferenceId==second.ToString()).ExecuteDeleteAsync();
            await db.StaffShifts.Where(s=>s.Id==first||s.Id==second).ExecuteDeleteAsync();
            await db.Set<CommunicationAction>().Where(a=>a.Id==action).ExecuteDeleteAsync();
        }
    }
}
