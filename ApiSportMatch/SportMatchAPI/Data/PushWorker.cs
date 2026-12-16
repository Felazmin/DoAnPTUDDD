using Microsoft.EntityFrameworkCore;
namespace SportMatchAPI.Data;

public sealed class PushWorker(IServiceScopeFactory scopes,ILogger<PushWorker> logger):BackgroundService {
    public static async Task<bool> Deliver(SportMatchDbContext db,IPushSender sender,PushSecrets secrets,Guid id,CancellationToken ct=default,ApiSessions? sessions=null){
        var now=DateTimeOffset.UtcNow;var lease=Guid.NewGuid();
        var claimed=await db.Set<PushDelivery>().Where(j=>j.Id==id&&j.State=="queued"&&j.NextAttempt<=now&&j.ExpiresAt>now&&(j.LeaseUntil==null||j.LeaseUntil<now)).ExecuteUpdateAsync(s=>s.SetProperty(j=>j.LeaseId,lease).SetProperty(j=>j.LeaseUntil,now.AddSeconds(45)).SetProperty(j=>j.Attempts,j=>j.Attempts+1),ct);
        if(claimed==0)return false;
        var job=await db.Set<PushDelivery>().AsNoTracking().SingleAsync(j=>j.Id==id,ct);
        var device=await db.Set<PushDevice>().AsNoTracking().SingleOrDefaultAsync(d=>d.Id==job.DeviceId,ct);
        async Task Finish(string state,string code)=>_ = await db.Set<PushDelivery>().Where(j=>j.Id==id&&j.State=="queued"&&j.LeaseId==lease).ExecuteUpdateAsync(s=>s.SetProperty(j=>j.State,state).SetProperty(j=>j.ErrorCode,code).SetProperty(j=>j.LeaseId,(Guid?)null).SetProperty(j=>j.LeaseUntil,(DateTimeOffset?)null),ct);
        if(!sender.Ready){await db.Set<PushDelivery>().Where(j=>j.Id==id&&j.LeaseId==lease).ExecuteUpdateAsync(s=>s.SetProperty(j=>j.LeaseUntil,(DateTimeOffset?)null).SetProperty(j=>j.NextAttempt,now.AddMinutes(1)),ct);return false;}
        var sessionValid=device?.SessionId==null||sessions!=null&&await sessions.Valid(device.SessionId.Value,ct);
        var valid=device is {Active:true,TokenHash:not null}&&device.BindingId==job.BindingId&&device.UserId==job.UserId&&sessionValid&&
            await db.Users.AnyAsync(u=>u.Id==job.UserId&&u.Active&&u.SecurityVersion==device.SecurityVersion&&(u.Role!="employee"||db.StaffProfiles.Any(p=>p.UserId==u.Id&&db.Users.Any(o=>o.Id==p.OwnerId&&o.Active))),ct)&&
            await db.Set<PushPreference>().AnyAsync(p=>p.UserId==job.UserId&&p.Enabled,ct)&&
            await db.Set<UserNotice>().AnyAsync(n=>n.Id==job.NoticeId&&n.RecipientId==job.UserId&&n.DeletedAt==null&&n.ReadAt==null,ct);
        if(valid)valid=await ReminderEligible(db,job,ct);
        if(!valid){await Finish("cancelled","ineligible");return false;}
        string token;
        try{token=secrets.Open(device!.TokenCipher);}catch(System.Security.Cryptography.CryptographicException){await Finish("failed","token_unavailable");return false;}
        using var timeout=CancellationTokenSource.CreateLinkedTokenSource(ct);timeout.CancelAfter(TimeSpan.FromSeconds(20));
        PushResult result;
        try{result=await sender.Send(new(token,job.NoticeId,job.BindingId,(int)(job.ExpiresAt-DateTimeOffset.UtcNow).TotalSeconds),timeout.Token);}
        catch(OperationCanceledException)when(!ct.IsCancellationRequested){result=new("retry","timeout");}
        if(result.Outcome=="sent"){
            await db.Set<PushDelivery>().Where(j=>j.Id==id&&j.State=="queued"&&j.LeaseId==lease).ExecuteUpdateAsync(s=>s.SetProperty(j=>j.State,"sent").SetProperty(j=>j.SentAt,DateTimeOffset.UtcNow).SetProperty(j=>j.ErrorCode,"").SetProperty(j=>j.LeaseUntil,(DateTimeOffset?)null).SetProperty(j=>j.LeaseId,(Guid?)null),ct);
            return true;
        }
        if(result.Outcome=="invalid"){
            await db.Set<PushDevice>().Where(d=>d.Id==device!.Id&&d.BindingId==job.BindingId&&d.TokenHash==device.TokenHash).ExecuteUpdateAsync(s=>s.SetProperty(d=>d.Active,false).SetProperty(d=>d.TokenHash,(string?)null).SetProperty(d=>d.TokenCipher,""),ct);
            await Finish("failed",result.Code);return false;
        }
        if(result.Outcome=="failed"||job.Attempts>=5){await Finish("failed",result.Code);return false;}
        var seconds=result.RetrySeconds??Math.Min(600,15*(1<<Math.Min(job.Attempts,5)));
        await db.Set<PushDelivery>().Where(j=>j.Id==id&&j.State=="queued"&&j.LeaseId==lease).ExecuteUpdateAsync(s=>s.SetProperty(j=>j.NextAttempt,DateTimeOffset.UtcNow.AddSeconds(seconds)).SetProperty(j=>j.ErrorCode,result.Code).SetProperty(j=>j.LeaseId,(Guid?)null).SetProperty(j=>j.LeaseUntil,(DateTimeOffset?)null),ct);
        return false;
    }
    static async Task<bool> ReminderEligible(SportMatchDbContext db,PushDelivery job,CancellationToken ct){
        var n=await db.Set<UserNotice>().AsNoTracking().SingleAsync(n=>n.Id==job.NoticeId,ct);
        if(!n.Kind.StartsWith("reminder.",StringComparison.Ordinal))return true;
        if(!Guid.TryParse(n.ReferenceId,out var id))return false;
        if(!await db.Set<CommunicationPreference>().AnyAsync(p=>p.UserId==job.UserId&&p.ReminderEnabled,ct))return false;
        var now=DateTimeOffset.UtcNow;
        switch(n.ReferenceKind){
            case "shift":return await db.StaffShifts.AnyAsync(s=>s.Id==id&&s.UserId==job.UserId&&!s.Cancelled&&s.CheckedInAt==null&&s.Start>now,ct);
            case "social":return await db.SocialOrders.AnyAsync(o=>o.Id==id&&o.CustomerId==job.UserId&&o.PaidAt!=null&&o.CheckedInAt==null&&o.CancelledAt==null&&o.CancellationState!="requested"&&o.Start>now&&db.SocialEvents.Any(e=>e.Id==o.EventId&&e.CancelledAt==null),ct);
            case "tournament":return await db.TournamentOrders.AnyAsync(o=>o.Id==id&&o.CustomerId==job.UserId&&o.PaidAt!=null&&o.CheckedInAt==null&&o.CancelledAt==null&&o.CancellationState!="requested"&&o.Start>now&&db.TournamentEvents.Any(e=>e.Id==o.EventId&&e.CancelledAt==null),ct);
            case "booking":
                var b=await db.Bookings.AsNoTracking().SingleOrDefaultAsync(b=>b.Id==id&&b.CustomerId==job.UserId&&b.PaidAt!=null&&b.CancelledAt==null&&b.CancellationState!="requested"&&b.Attendance=="pending",ct);
                return b!=null&&new DateTimeOffset(b.Date.ToDateTime(TimeOnly.MinValue).AddHours(b.StartHour),TimeSpan.FromHours(7))>now;
            default:return false;
        }
    }

    protected override async Task ExecuteAsync(CancellationToken ct){
        using var timer=new PeriodicTimer(TimeSpan.FromSeconds(2));
        while(await timer.WaitForNextTickAsync(ct))try{
            await using var scope=scopes.CreateAsyncScope();var db=scope.ServiceProvider.GetRequiredService<SportMatchDbContext>();var sender=scope.ServiceProvider.GetRequiredService<IPushSender>();
            var now=DateTimeOffset.UtcNow;
            await db.Set<PushDelivery>().Where(j=>j.State=="queued"&&j.ExpiresAt<=now).ExecuteUpdateAsync(s=>s.SetProperty(j=>j.State,"expired").SetProperty(j=>j.ErrorCode,"expired"),ct);
            if(!sender.Ready)continue;
            var ids=await db.Set<PushDelivery>().Where(j=>j.State=="queued"&&j.NextAttempt<=now&&(j.LeaseUntil==null||j.LeaseUntil<now)).OrderBy(j=>j.NextAttempt).Take(20).Select(j=>j.Id).ToArrayAsync(ct);
            foreach(var id in ids)await Deliver(db,sender,scope.ServiceProvider.GetRequiredService<PushSecrets>(),id,ct,scope.ServiceProvider.GetRequiredService<ApiSessions>());
        }catch(OperationCanceledException)when(ct.IsCancellationRequested){break;}catch(Exception){logger.LogWarning("Push pass deferred; pending deliveries remain in SQL. No tokens or provider bodies logged.");}
    }
}
