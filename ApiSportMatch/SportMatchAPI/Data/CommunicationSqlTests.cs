using Microsoft.EntityFrameworkCore;
namespace SportMatchAPI.Data;

// Explicit development command only; SQL integration coverage without extra packages or HTTP test backdoors.
public static class CommunicationSqlTests {
    static void Need(bool value,string label){if(!value)throw new InvalidOperationException("FAIL "+label);Console.WriteLine("PASS "+label);}
    public static async Task Run(SportMatchDbContext db){
        var customer=await db.Users.SingleAsync(u=>u.Identifier=="demo@nvh.vn");
        var other=await db.Users.SingleAsync(u=>u.Identifier=="minhphat@nvh.demo");
        var admin=await db.Users.SingleAsync(u=>u.Identifier=="admin@nvh.demo");
        var staff=await db.Users.FirstAsync(u=>u.Role=="employee"&&u.Active);
        var court=await db.Courts.FirstAsync(c=>c.VenueId=="cong-thuong-api");
        var venue=await db.Venues.SingleAsync(v=>v.Id==court.VenueId);
        var shiftId=Guid.NewGuid();var bookingId=Guid.NewGuid();var ticketId=Guid.NewGuid();
        var socialId=Guid.NewGuid();var tournamentId=Guid.NewGuid();
        var socialEventId=Guid.NewGuid();var tournamentEventId=Guid.NewGuid();var postId=Guid.NewGuid();
        var marker="communication-sql-"+Guid.NewGuid().ToString("N");
        var originalPreference=await db.Set<CommunicationPreference>().AsNoTracking().SingleOrDefaultAsync(p=>p.UserId==staff.Id);
        var refs=new[]{shiftId.ToString(),bookingId.ToString(),ticketId.ToString(),socialId.ToString(),tournamentId.ToString(),postId.ToString()};
        try{
            // No HTTP requests are made: domain notices must already exist immediately after SaveChanges.
            var shift=new StaffShift{Id=shiftId,UserId=staff.Id,VenueId=venue.Id,Start=DateTimeOffset.UtcNow.AddMinutes(10),Hours=1,Note=marker};db.Add(shift);await db.SaveChangesAsync();
            Need(await db.Set<UserNotice>().AnyAsync(n=>n.RecipientId==staff.Id&&n.ReferenceId==shiftId.ToString()&&n.Kind=="shift.changed"),"domain shift notice exists while client is closed");
            var first=await db.Set<UserNotice>().CountAsync(n=>n.ReferenceId==shiftId.ToString());
            db.Entry(shift).Property(x=>x.Note).IsModified=true;await db.SaveChangesAsync();
            Need(first==await db.Set<UserNotice>().CountAsync(n=>n.ReferenceId==shiftId.ToString()),"forced same-state save does not create a notice");
            shift.Note=marker+" changed";await db.SaveChangesAsync();shift.Note=marker;await db.SaveChangesAsync();
            Need(first+2==await db.Set<UserNotice>().CountAsync(n=>n.ReferenceId==shiftId.ToString()),"changed-back semantic state emits distinct original-revision event");
            var rollbackId=Guid.NewGuid();await using(var tx=await db.Database.BeginTransactionAsync()){
                db.Add(new StaffShift{Id=rollbackId,UserId=staff.Id,VenueId=venue.Id,Start=DateTimeOffset.UtcNow.AddDays(1),Hours=1,Note=marker});await db.SaveChangesAsync();await tx.RollbackAsync();
            }db.ChangeTracker.Clear();
            Need(!await db.StaffShifts.AnyAsync(s=>s.Id==rollbackId)&&!await db.Set<UserNotice>().AnyAsync(n=>n.ReferenceId==rollbackId.ToString()),"domain rollback rolls notice back atomically");
            var booking=new Booking{Id=bookingId,CustomerId=customer.Id,RequestId=Guid.NewGuid(),CourtId=court.Id,Date=DateOnly.FromDateTime(DateTime.Now.AddDays(5)),StartHour=10,Hours=1,HourlyPrice=120000,Total=120000,ContactName=customer.DisplayName,ContactPhone="0901234567",CreatedAt=DateTimeOffset.UtcNow};db.Add(booking);await db.SaveChangesAsync();
            booking.PaidAt=DateTimeOffset.UtcNow;booking.PaidBy=venue.OwnerId;await db.SaveChangesAsync();
            booking.CancellationState="approved";booking.CancelledAt=DateTimeOffset.UtcNow;booking.RefundAmount=120000;await db.SaveChangesAsync();booking.RefundedAt=DateTimeOffset.UtcNow;booking.RefundedBy=venue.OwnerId;booking.RefundMethod="cash";await db.SaveChangesAsync();
            Need(await db.Set<UserNotice>().AnyAsync(n=>n.ReferenceId==bookingId.ToString()&&n.Kind=="booking.paidat")&&await db.Set<UserNotice>().AnyAsync(n=>n.ReferenceId==bookingId.ToString()&&n.Kind=="booking.refundedat"),"booking paid cancellation refund produce durable notices");
            var ticket=new SupportTicket{Id=ticketId,CreatorId=customer.Id,Subject="Kiểm thử thông báo",Message="Kiểm thử phản hồi hỗ trợ khi ứng dụng đóng.",CreatedAt=DateTimeOffset.UtcNow,UpdatedAt=DateTimeOffset.UtcNow};db.Add(ticket);await db.SaveChangesAsync();db.Add(new SupportMessage{Id=Guid.NewGuid(),TicketId=ticketId,AuthorId=admin.Id,Message="Bộ phận hỗ trợ đã phản hồi.",CreatedAt=DateTimeOffset.UtcNow});await db.SaveChangesAsync();
            Need(await db.Set<UserNotice>().AnyAsync(n=>n.ReferenceId==ticketId.ToString()&&n.RecipientId==customer.Id&&n.Kind=="support.reply"),"support admin reply notifies requester without opening client");
            var post=new CommunityPost{Id=postId,AuthorId=other.Id,GroupId="public",Message="Bài viết kiểm thử thông báo kiểm duyệt.",CreatedAt=DateTimeOffset.UtcNow,UpdatedAt=DateTimeOffset.UtcNow};db.Add(post);await db.SaveChangesAsync();post.Hidden=true;post.Reason="Nội dung kiểm thử bị ẩn";await db.SaveChangesAsync();
            Need(await db.Set<UserNotice>().AnyAsync(n=>n.ReferenceId==postId.ToString()&&n.RecipientId==other.Id&&n.Kind=="moderation.post"),"moderation emits author-only notice on commit");
            var se=new SocialEvent{Id=socialEventId,VenueId=venue.Id,Title=marker,Description="Sự kiện kiểm thử thông báo.",Start=DateTimeOffset.UtcNow.AddDays(7),Minutes=60,Capacity=10,Price=100000,Active=true,CreatedAt=DateTimeOffset.UtcNow,CreateHash=marker};db.Add(se);
            var te=new TournamentEvent{Id=tournamentEventId,VenueId=venue.Id,Title=marker,Description="Giải kiểm thử thông báo.",Start=DateTimeOffset.UtcNow.AddDays(8),Minutes=60,Capacity=10,Price=100000,Active=true,CreatedAt=DateTimeOffset.UtcNow,CreateHash=marker};db.Add(te);await db.SaveChangesAsync();
            var so=new SocialOrder{Id=socialId,EventId=se.Id,CustomerId=customer.Id,Quantity=1,UnitPrice=100000,Total=100000,EventTitle=marker,VenueName=venue.Name,VenueAddress=venue.Address,Start=se.Start,Minutes=60,ContactName=customer.DisplayName,ContactPhone="0901234567",CreatedAt=DateTimeOffset.UtcNow,Deadline=DateTimeOffset.UtcNow.AddMinutes(15),QrSecret=marker,CreateHash=marker};
            var to=new TournamentOrder{Id=tournamentId,EventId=te.Id,CustomerId=other.Id,Quantity=1,UnitPrice=100000,Total=100000,EventTitle=marker,VenueName=venue.Name,VenueAddress=venue.Address,Start=te.Start,Minutes=60,ContactName=other.DisplayName,ContactPhone="0909000014",CreatedAt=DateTimeOffset.UtcNow,Deadline=DateTimeOffset.UtcNow.AddMinutes(15),QrSecret=marker,CreateHash=marker,TeamName="Đội thử",PartnerName="Bạn thử",BirthYear=2000,SkillLevel="3.0",Email="test@example.invalid",AcceptedTerms=true};db.Add(so);db.Add(to);await db.SaveChangesAsync();
            so.PaymentState="paid";so.PaidAt=DateTimeOffset.UtcNow;so.PaidBy=venue.OwnerId;to.PaymentState="paid";to.PaidAt=DateTimeOffset.UtcNow;to.PaidBy=venue.OwnerId;await db.SaveChangesAsync();
            so.CancelledAt=DateTimeOffset.UtcNow;so.CancellationState="approved";so.RefundAmount=100000;to.CancelledAt=DateTimeOffset.UtcNow;to.CancellationState="approved";to.RefundAmount=100000;await db.SaveChangesAsync();
            so.RefundedAt=DateTimeOffset.UtcNow;so.RefundedBy=venue.OwnerId;so.RefundMethod="cash";to.RefundedAt=DateTimeOffset.UtcNow;to.RefundedBy=venue.OwnerId;to.RefundMethod="cash";await db.SaveChangesAsync();
            Need(await db.Set<UserNotice>().AnyAsync(n=>n.ReferenceId==socialId.ToString()&&n.Kind=="social.refundedat")&&await db.Set<UserNotice>().AnyAsync(n=>n.ReferenceId==tournamentId.ToString()&&n.Kind=="tournament.refundedat"),"social and tournament payment cancellation refund commit notices");
            db.ChangeTracker.Clear();var pref=await db.Set<CommunicationPreference>().SingleOrDefaultAsync(p=>p.UserId==staff.Id);if(pref==null){pref=new(){UserId=staff.Id};db.Add(pref);}pref.ReminderEnabled=false;pref.ReminderMinutes=15;await db.SaveChangesAsync();
            await CommunicationReminderWorker.Tick(db,default);Need(!await db.Set<UserNotice>().AnyAsync(n=>n.ReferenceId==shiftId.ToString()&&n.Kind=="reminder.shift"),"disabled reminder preference honored");
            pref.ReminderEnabled=true;await db.SaveChangesAsync();await CommunicationReminderWorker.Tick(db,default);db.ChangeTracker.Clear();await CommunicationReminderWorker.Tick(db,default);
                        Need(await db.Set<UserNotice>().CountAsync(n=>n.ReferenceId==shiftId.ToString()&&n.Kind=="reminder.shift")==1,"repeat worker pass is idempotent");
            var opts=new DbContextOptionsBuilder<SportMatchDbContext>().UseSqlServer(db.Database.GetConnectionString()).Options;
            await using(var workerA=new SportMatchDbContext(opts))await using(var workerB=new SportMatchDbContext(opts))await Task.WhenAll(CommunicationReminderWorker.Tick(workerA,default),CommunicationReminderWorker.Tick(workerB,default));
            Need(await db.Set<UserNotice>().CountAsync(n=>n.ReferenceId==shiftId.ToString()&&n.Kind=="reminder.shift")==1,"concurrent independent workers retain one durable reminder");
            var notice=await db.Set<UserNotice>().SingleAsync(n=>n.ReferenceId==shiftId.ToString()&&n.Kind=="reminder.shift");notice.DeletedAt=DateTimeOffset.UtcNow;await db.SaveChangesAsync();await CommunicationReminderWorker.Tick(db,default);
            Need(await db.Set<UserNotice>().CountAsync(n=>n.ReferenceId==shiftId.ToString()&&n.Kind=="reminder.shift")==1&&notice.DeletedAt!=null,"deleted reminder tombstone never resurrects");
            db.ChangeTracker.Clear();shift=await db.StaffShifts.SingleAsync(s=>s.Id==shiftId);shift.Cancelled=true;await db.SaveChangesAsync();await CommunicationReminderWorker.Tick(db,default);
            Need(!await db.Set<UserNotice>().AnyAsync(n=>n.ReferenceId==shiftId.ToString()&&n.Kind=="reminder.shift"&&n.DeletedAt==null),"cancelled shift does not regenerate reminder");
            Console.WriteLine("Communication SQL integration checks completed.");
        }finally{
            db.ChangeTracker.Clear();await db.Set<UserNotice>().Where(n=>refs.Contains(n.ReferenceId)).ExecuteDeleteAsync();
            await db.Set<SupportMessage>().Where(m=>m.TicketId==ticketId).ExecuteDeleteAsync();await db.Set<SupportTicket>().Where(t=>t.Id==ticketId).ExecuteDeleteAsync();await db.Set<CommunityPost>().Where(p=>p.Id==postId).ExecuteDeleteAsync();
            await db.Bookings.Where(b=>b.Id==bookingId).ExecuteDeleteAsync();await db.StaffShifts.Where(s=>s.Id==shiftId).ExecuteDeleteAsync();await db.SocialOrders.Where(o=>o.Id==socialId).ExecuteDeleteAsync();await db.TournamentOrders.Where(o=>o.Id==tournamentId).ExecuteDeleteAsync();await db.SocialEvents.Where(e=>e.Id==socialEventId).ExecuteDeleteAsync();await db.TournamentEvents.Where(e=>e.Id==tournamentEventId).ExecuteDeleteAsync();
            var p=await db.Set<CommunicationPreference>().SingleOrDefaultAsync(p=>p.UserId==staff.Id);if(p!=null){if(originalPreference==null)db.Remove(p);else{p.ReminderEnabled=originalPreference.ReminderEnabled;p.ReminderMinutes=originalPreference.ReminderMinutes;}}await db.SaveChangesAsync();
        }
    }
}

