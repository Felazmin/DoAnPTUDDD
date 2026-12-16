using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.ChangeTracking;
namespace SportMatchAPI.Data;

public static class CommunicationNotices {
    static string State(string value)=>value switch {"pending"=>"chờ duyệt","approved"=>"đã duyệt","rejected"=>"đã từ chối","withdrawn"=>"đã rút","suspended"=>"tạm dừng","draft"=>"bản nháp",_=>"đã cập nhật"};
    // Called before base.SaveChanges, while holding notice-append until the domain transaction commits.
    // Only value transitions count; forced IsModified and same-state retries do not create events.
    public static void Capture(SportMatchDbContext db){
        db.ChangeTracker.DetectChanges();
        foreach(var e in db.ChangeTracker.Entries().Where(e=>e.State is EntityState.Added or EntityState.Modified or EntityState.Deleted).ToArray()){
            bool Added()=>e.State==EntityState.Added;
            bool Changed(string p)=>e.Metadata.FindProperty(p)!=null&&e.State==EntityState.Modified&&!Equals(e.Property(p).OriginalValue,e.Property(p).CurrentValue);
            void Emit(Guid recipient,string kind,string reference,string id,string title,string body,object semantic){
                var previous=e.Metadata.FindProperty("Revision")==null?"":Convert.ToBase64String((byte[]?)e.Property("Revision").OriginalValue??[]);
                var key=kind+":"+id+":"+SocialRules.Hash(new{previous,semantic});
                Add(db,recipient,key,kind,reference,id,title,body);
            }
            void Order(Guid customer,string reference,Guid id){
                foreach(var p in new[]{"PaidAt","CancellationState","CancelledAt","RefundedAt","PaymentState"})
                    if(Changed(p) && !(p=="PaymentState"&&Changed("PaidAt")) && !(p=="CancellationState"&&Changed("CancelledAt")))Emit(customer,reference+"."+p.ToLowerInvariant(),reference,id.ToString(),"Cập nhật đơn đặt sân",p switch{"PaidAt"=>"Đơn của bạn đã được xác nhận thanh toán.","RefundedAt"=>"Đơn của bạn đã được hoàn tiền.","CancelledAt"=>"Đơn của bạn đã được hủy.","CancellationState"=>"Yêu cầu hủy đơn đã thay đổi trạng thái.",_=>"Trạng thái chứng từ thanh toán đã được cập nhật."},new{property=p,value=e.Property(p).CurrentValue});
            }
            switch(e.Entity){
                case Booking b:
                    if(Added())Emit(b.CustomerId,"booking.created","booking",b.Id.ToString(),"Đặt sân thành công","Đơn đặt sân của bạn đã được lưu.",b.RequestId);
                    else Order(b.CustomerId,"booking",b.Id);break;
                case SocialOrder o:
                    if(Added())Emit(o.CustomerId,"social.created","social",o.Id.ToString(),"Đăng ký giao lưu","Vé giao lưu của bạn đã được lưu.",o.Id);else Order(o.CustomerId,"social",o.Id);break;
                case TournamentOrder o:
                    if(Added())Emit(o.CustomerId,"tournament.created","tournament",o.Id.ToString(),"Đăng ký giải đấu","Đăng ký giải đấu của bạn đã được lưu.",o.Id);else Order(o.CustomerId,"tournament",o.Id);break;
                case StaffShift s:
                    if(Added()||Changed("Start")||Changed("Hours")||Changed("Cancelled")||Changed("UserId")||Changed("VenueId")||Changed("Note")){
                        var semantic=new{s.UserId,s.Start,s.Hours,s.Cancelled,s.VenueId,s.Note};
                        Emit(s.UserId,"shift.changed","shift",s.Id.ToString(),"Cập nhật ca làm",s.Cancelled?"Ca làm đã bị hủy.":"Bạn có ca làm được phân công hoặc thay đổi.",semantic);
                        if(Changed("UserId"))Emit((Guid)e.Property("UserId").OriginalValue!,"shift.reassigned","shift",s.Id.ToString(),"Thay đổi phân công","Ca làm đã được chuyển cho nhân viên khác.",semantic);
                    }break;
                case ShiftChange s:
                    if(Changed("State"))Emit(s.UserId,"shift.request","shift",s.ShiftId.ToString(),"Yêu cầu đổi ca","Yêu cầu đổi ca của bạn: "+State(s.State),new{s.Id,s.State});break;
                case SupportMessage s when Added():
                    var ticket=db.Set<SupportTicket>().Local.FirstOrDefault(t=>t.Id==s.TicketId)??db.Set<SupportTicket>().Single(t=>t.Id==s.TicketId);
                    if(ticket.CreatorId!=s.AuthorId)Emit(ticket.CreatorId,"support.reply","ticket",ticket.Id.ToString(),"Phản hồi hỗ trợ","Yêu cầu hỗ trợ của bạn có phản hồi mới.",s.Id);
                    else foreach(var admin in db.Users.Where(u=>u.Active&&u.Role=="admin").Select(u=>u.Id).ToArray())Emit(admin,"support.customer_reply","ticket",ticket.Id.ToString(),"Phản hồi hỗ trợ","Yêu cầu hỗ trợ có phản hồi mới.",s.Id);break;
                case SupportTicket t:
                    if(Changed("Closed"))Emit(t.CreatorId,"support.state","ticket",t.Id.ToString(),"Trạng thái hỗ trợ",t.Closed?"Yêu cầu hỗ trợ đã đóng.":"Yêu cầu hỗ trợ đã mở lại.",t.Closed);break;
                case CommunityPost p:
                    if(Changed("Hidden"))Emit(p.AuthorId,"moderation.post","post",p.Id.ToString(),"Kiểm duyệt bài viết",p.Hidden?"Bài viết của bạn đã bị ẩn: "+p.Reason:"Bài viết của bạn đã được hiển thị.",new{p.Hidden,p.Reason});break;
                case EngagementReview r:
                    if(Changed("Hidden"))Emit(r.AuthorId,"moderation.review","review",r.Id.ToString(),"Kiểm duyệt đánh giá",r.Hidden?"Đánh giá của bạn đã bị ẩn: "+r.Reason:"Đánh giá của bạn đã được hiển thị.",new{r.Hidden,r.Reason});break;
                case CommunityGroup g:
                    if(Changed("State"))Emit(g.OwnerId,"moderation.group","group",g.Id,"Kiểm duyệt nhóm","Trạng thái nhóm: "+State(g.State)+". "+g.Reason,new{g.State,g.Reason});break;
                case CommunityMember m:
                    if(Changed("State"))Emit(m.UserId,"community.membership","group",m.GroupId,"Thành viên nhóm","Trạng thái tham gia nhóm: "+State(m.State),new{m.Id,m.State});break;
                case Venue v:
                    if(Changed("ReviewState")||Changed("AdminSuspended"))Emit(v.OwnerId,"moderation.venue","venue",v.Id,"Xét duyệt cơ sở",(v.AdminSuspended?"Cơ sở tạm bị khóa.":"Trạng thái cơ sở: "+State(v.ReviewState)+".")+" "+v.ReviewNote,new{v.ReviewState,v.AdminSuspended,v.ReviewNote});break;
            }
        }
    }
    public static void Add(SportMatchDbContext db,Guid user,string key,string kind,string reference,string id,string title,string body){
        if(db.Set<UserNotice>().Local.Any(n=>n.RecipientId==user&&n.EventKey==key)||db.Set<UserNotice>().Any(n=>n.RecipientId==user&&n.EventKey==key))return;
        db.Add(new UserNotice{RecipientId=user,EventKey=key,Kind=kind,ReferenceKind=reference,ReferenceId=id,Title=title,Message=body,CreatedAt=DateTimeOffset.UtcNow});
    }
}

public sealed class CommunicationReminderWorker(IServiceScopeFactory scopes,ILogger<CommunicationReminderWorker> logger):BackgroundService {
    public static async Task Tick(SportMatchDbContext db,CancellationToken ct){
        await using var tx=await db.Database.BeginTransactionAsync(ct);
        await CommunicationModels.Lock(db,"reminder-worker",ct);
        // All notice appenders hold this lock through commit, including domain writes.
        await CommunicationModels.Lock(db,"notice-append",ct);
        var now=DateTimeOffset.UtcNow;var until=now.AddMinutes(60);var local=now.ToOffset(TimeSpan.FromHours(7));var date=DateOnly.FromDateTime(local.DateTime);
        var prefs=await db.Set<CommunicationPreference>().AsNoTracking().ToDictionaryAsync(p=>p.UserId,ct);
        void Remind(Guid user,string kind,string id,DateTimeOffset start){
            prefs.TryGetValue(user,out var p);if(p is null||!p.ReminderEnabled||start<=now||start>now.AddMinutes(p.ReminderMinutes))return;
            CommunicationNotices.Add(db,user,$"reminder:{kind}:{id}:{start.UtcTicks}","reminder."+kind,kind,id,"Sắp đến giờ","Lịch của bạn bắt đầu lúc "+start.ToOffset(TimeSpan.FromHours(7)).ToString("HH:mm dd/MM/yyyy")+".");
        }
        foreach(var b in await db.Bookings.AsNoTracking().Where(b=>b.Date>=date&&b.Date<=date.AddDays(1)&&b.CancelledAt==null&&b.CancellationState!="requested"&&b.PaidAt!=null&&b.Attendance=="pending"&&db.Users.Any(u=>u.Id==b.CustomerId&&u.Active)).ToListAsync(ct))Remind(b.CustomerId,"booking",b.Id.ToString(),new DateTimeOffset(b.Date.ToDateTime(TimeOnly.MinValue).AddHours(b.StartHour),TimeSpan.FromHours(7)));
        foreach(var o in await db.SocialOrders.AsNoTracking().Where(o=>o.Start>now&&o.Start<=until&&o.PaidAt!=null&&o.CheckedInAt==null&&o.CancelledAt==null&&o.CancellationState!="requested"&&db.SocialEvents.Any(e=>e.Id==o.EventId&&e.CancelledAt==null)&&db.Users.Any(u=>u.Id==o.CustomerId&&u.Active)).ToListAsync(ct))Remind(o.CustomerId,"social",o.Id.ToString(),o.Start);
        foreach(var o in await db.TournamentOrders.AsNoTracking().Where(o=>o.Start>now&&o.Start<=until&&o.PaidAt!=null&&o.CheckedInAt==null&&o.CancelledAt==null&&o.CancellationState!="requested"&&db.TournamentEvents.Any(e=>e.Id==o.EventId&&e.CancelledAt==null)&&db.Users.Any(u=>u.Id==o.CustomerId&&u.Active)).ToListAsync(ct))Remind(o.CustomerId,"tournament",o.Id.ToString(),o.Start);
        foreach(var s in await db.StaffShifts.AsNoTracking().Where(s=>!s.Cancelled&&s.CheckedInAt==null&&s.Start>now&&s.Start<=until&&db.Users.Any(u=>u.Id==s.UserId&&u.Active)).ToListAsync(ct))Remind(s.UserId,"shift",s.Id.ToString(),s.Start);
        await db.SaveChangesAsync(ct);await tx.CommitAsync(ct);
    }
    protected override async Task ExecuteAsync(CancellationToken ct){
        using var timer=new PeriodicTimer(TimeSpan.FromSeconds(20));do{try{await using var scope=scopes.CreateAsyncScope();await Tick(scope.ServiceProvider.GetRequiredService<SportMatchDbContext>(),ct);}catch(OperationCanceledException)when(ct.IsCancellationRequested){break;}catch(Exception ex){logger.LogWarning(ex,"Reminder pass deferred; retries retain event keys.");}}while(await timer.WaitForNextTickAsync(ct));
    }
}



