using System.Collections.Concurrent;
using System.Security.Claims;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.SignalR;
using Microsoft.EntityFrameworkCore;
namespace SportMatchAPI.Data;

// Only invalidation hints cross the hub. Authorized REST endpoints remain the source of data.
// Appended in the same SQL transaction as domain data; the dispatcher reads committed rows.
public sealed class LiveChange {
    public long Id { get; set; }
    public Guid? UserId { get; set; } // null means a public catalogue invalidation
    public string Scope { get; set; } = "";
    public DateTimeOffset CreatedAt { get; set; }
    public DateTimeOffset? DispatchedAt { get; set; }
}
public static class LiveChanges {
    public static void Configure(ModelBuilder model) => model.Entity<LiveChange>(e => {
        e.HasKey(x=>x.Id); e.Property(x=>x.Id).UseIdentityColumn();
        e.Property(x=>x.Scope).HasMaxLength(24);
        e.HasIndex(x=>new{x.DispatchedAt,x.Id});
    });
    public static void Capture(SportMatchDbContext db) {
        var targets=new HashSet<(Guid?,string)>();
        void Add(Guid? user,string scope)=>targets.Add((user,scope));
        Guid[]? admins=null;
        void Admins(){admins??=db.Users.Where(u=>u.Active&&u.Role=="admin").Select(u=>u.Id).ToArray();foreach(var a in admins)Add(a,"reports");}
        void Venue(string? id,string scope,Guid? customer=null){
            if(customer.HasValue)Add(customer,scope);
            if(id is null)return;
            var owner=db.Venues.Local.FirstOrDefault(v=>v.Id==id)?.OwnerId??db.Venues.Where(v=>v.Id==id).Select(v=>(Guid?)v.OwnerId).FirstOrDefault();
            if(owner.HasValue){Add(owner,scope);Add(owner,"reports");}
            var staff=(from s in db.StaffProfiles join v in db.StaffVenues on s.UserId equals v.UserId where v.VenueId==id&&s.Schedule select new{s.UserId,s.Reports}).ToArray();
            foreach(var s in staff){Add(s.UserId,scope);if(s.Reports)Add(s.UserId,"reports");}
        }
        string? CourtVenue(int id)=>db.Courts.Local.FirstOrDefault(c=>c.Id==id)?.VenueId??db.Courts.Where(c=>c.Id==id).Select(c=>c.VenueId).FirstOrDefault();
        foreach(var entry in db.ChangeTracker.Entries().Where(e=>e.State is EntityState.Added or EntityState.Deleted||e.State==EntityState.Modified&&e.Properties.Any(p=>p.IsModified&&!Equals(p.OriginalValue,p.CurrentValue))).ToArray()) {
            switch(entry.Entity){
                case LiveChange: break;
                case ManagedCourtType: Add(null,"court-types");Admins();break;
                case BookingVoucherCampaign: Add(null,"vouchers");Admins();break;
                case BookingVoucherUse: Add(null,"vouchers");break;
                case OwnerBankAccount a: Add(a.OwnerId,"venues");break;
                case Booking b: Venue(CourtVenue(b.CourtId),"bookings",b.CustomerId);Add(null,"catalog");Admins();break;
                case SocialOrder o: Venue(db.SocialEvents.Local.FirstOrDefault(e=>e.Id==o.EventId)?.VenueId??db.SocialEvents.Where(e=>e.Id==o.EventId).Select(e=>e.VenueId).FirstOrDefault(),"social",o.CustomerId);Add(null,"social");Admins();break;
                case TournamentOrder o: Venue(db.TournamentEvents.Local.FirstOrDefault(e=>e.Id==o.EventId)?.VenueId??db.TournamentEvents.Where(e=>e.Id==o.EventId).Select(e=>e.VenueId).FirstOrDefault(),"tournaments",o.CustomerId);Add(null,"tournaments");Admins();break;
                case Venue v: Add(null,"catalog");Venue(v.Id,"venues");Admins();break;
                case VenueSubmission v: Venue(v.VenueId,"venues");Admins();break;
                case Court c: Add(null,"catalog");Venue(c.VenueId,"venues");Admins();break;
                case CourtBlock c: Add(null,"catalog");Venue(CourtVenue(c.CourtId),"bookings");break;
                case PriceBand p: Add(null,"catalog");Venue(CourtVenue(p.CourtId),"venues");break;
                case SocialEvent e: Add(null,"social");Venue(e.VenueId,"social");Admins();break;
                case TournamentEvent e: Add(null,"tournaments");Venue(e.VenueId,"tournaments");Admins();break;
                case TournamentMatch m: Add(null,"tournaments");break;
                case StaffShift s: Add(s.UserId,"staff");Venue(s.VenueId,"staff");break;
                case ShiftChange s: Add(s.UserId,"staff");var shift=db.StaffShifts.Local.FirstOrDefault(v=>v.Id==s.ShiftId)??db.StaffShifts.Find(s.ShiftId);if(shift!=null)Venue(shift.VenueId,"staff");break;
                case StaffProfile s: Add(s.UserId,"access");Add(s.OwnerId,"staff");Admins();break;
                case StaffVenue s: Add(s.UserId,"access");break;
                case ApiUser u:
                    Add(u.Id,"access");
                    if(entry.State==EntityState.Added||new[]{"DisplayName","Active","Role","AvatarFileId"}.Any(p=>entry.Property(p).IsModified)){Add(null,"directory");Admins();}
                    break;
                case FirebaseIdentity f: Add(f.UserId,"identity");break;
                case DirectMessage m: Add(m.SenderId,"communication");Add(m.ReceiverId,"communication");break;
                case DirectConversation c: Add(c.UserA,"communication");Add(c.UserB,"communication");break;
                case UserNotice n: Add(n.RecipientId,"communication");break;
                case VenueFavorite f: Add(f.UserId,"communication");break;
                case PushPreference p: Add(p.UserId,"push");break;
                case CommunicationPreference p: Add(p.UserId,"communication");break;
                case CommunicationAction a: Add(a.ActorId,"communication");break;
                case EngagementReview r: Add(null,"catalog");Add(r.AuthorId,"engagement");Admins();break;
                case CommunityGroup g: Add(null,"engagement");Add(g.OwnerId,"engagement");Admins();break;
                case CommunityMember m:
                    Add(m.UserId,"engagement");var owner=db.Set<CommunityGroup>().Where(g=>g.Id==m.GroupId).Select(g=>(Guid?)g.OwnerId).FirstOrDefault();if(owner.HasValue)Add(owner,"engagement");Admins();break;
                case CommunityPost p:
                    Add(p.AuthorId,"engagement");foreach(var member in db.Set<CommunityMember>().Where(m=>m.GroupId==p.GroupId&&m.State=="approved").Select(m=>m.UserId).ToArray())Add(member,"engagement");Admins();break;
                case SupportTicket t: Add(t.CreatorId,"engagement");Admins();foreach(var a in admins!)Add(a,"engagement");break;
                case SupportMessage m:
                    var ticket=db.Set<SupportTicket>().Local.FirstOrDefault(t=>t.Id==m.TicketId)??db.Set<SupportTicket>().Find(m.TicketId);if(ticket!=null)Add(ticket.CreatorId,"engagement");Admins();foreach(var a in admins!)Add(a,"engagement");break;
            }
        }
        foreach(var (user,scope) in targets)db.Add(new LiveChange{UserId=user,Scope=scope,CreatedAt=DateTimeOffset.UtcNow});
    }
}
public sealed record LiveSession(Guid User,string Role,int Version,Action Abort,Guid? SessionId=null);
public sealed class LiveSessions {
    public ConcurrentDictionary<string,LiveSession> Connections {get;} = new();
    public static async Task<bool> Valid(SportMatchDbContext db,LiveSession s,CancellationToken ct)=>
        await db.Users.AnyAsync(u=>u.Id==s.User&&u.Active&&u.Role==s.Role&&u.SecurityVersion==s.Version,ct)&&
        (s.Role!="employee"||await db.StaffProfiles.AnyAsync(p=>p.UserId==s.User&&db.Users.Any(o=>o.Id==p.OwnerId&&o.Active),ct));
}
[Authorize]
public sealed class UpdatesHub(LiveSessions sessions,SportMatchDbContext db):Hub {
    public override async Task OnConnectedAsync(){
        var principal=Context.User!;
        var s=new LiveSession(Guid.Parse(principal.FindFirstValue(ClaimTypes.NameIdentifier)!),principal.FindFirstValue(ClaimTypes.Role)!,int.Parse(principal.FindFirstValue("auth_version")??"0"),Context.Abort,Guid.TryParse(principal.FindFirstValue("session_id"),out var sessionId)?sessionId:null);
        if(!await LiveSessions.Valid(db,s,Context.ConnectionAborted)){Context.Abort();return;}
        sessions.Connections[Context.ConnectionId]=s;await base.OnConnectedAsync();
    }
    public override Task OnDisconnectedAsync(Exception? exception){sessions.Connections.TryRemove(Context.ConnectionId,out _);return base.OnDisconnectedAsync(exception);}
    // No client-selectable users, venues, or groups. A client cannot subscribe to somebody else's data.
}
public sealed class LiveDispatcher(IServiceScopeFactory scopes,LiveSessions sessions,IHubContext<UpdatesHub> hub,ILogger<LiveDispatcher> logger):BackgroundService {
    protected override async Task ExecuteAsync(CancellationToken ct){
        using var timer=new PeriodicTimer(TimeSpan.FromMilliseconds(500));
        while(await timer.WaitForNextTickAsync(ct))try{
            await using var scope=scopes.CreateAsyncScope();var db=scope.ServiceProvider.GetRequiredService<SportMatchDbContext>();
            var valid=new List<KeyValuePair<string,LiveSession>>();
            foreach(var pair in sessions.Connections.ToArray()){
                if(await LiveSessions.Valid(db,pair.Value,ct)&&(pair.Value.SessionId==null||await scope.ServiceProvider.GetRequiredService<ApiSessions>().Valid(pair.Value.SessionId.Value,ct)))valid.Add(pair);
                else{sessions.Connections.TryRemove(pair.Key,out _);pair.Value.Abort();}
            }
            var events=await db.Set<LiveChange>().AsNoTracking().Where(e=>e.DispatchedAt==null).OrderBy(e=>e.Id).Take(200).ToArrayAsync(ct);
            foreach(var e in events){
                var connections=valid.Where(p=>e.UserId==null||p.Value.User==e.UserId).Select(p=>p.Key).ToArray();
                if(connections.Length>0)await hub.Clients.Clients(connections).SendAsync("Changed",new{sequence=e.Id,scope=e.Scope},ct);
            }
            if(events.Length>0){var ids=events.Select(e=>e.Id).ToArray();await db.Set<LiveChange>().Where(e=>ids.Contains(e.Id)).ExecuteUpdateAsync(s=>s.SetProperty(e=>e.DispatchedAt,DateTimeOffset.UtcNow),ct);}
            // Bounded retention. The hub is an invalidation channel; durable history is in domain tables.
            var cutoff=DateTimeOffset.UtcNow.AddDays(-7);
            await db.Set<LiveChange>().Where(e=>e.DispatchedAt<cutoff).OrderBy(e=>e.Id).Take(200).ExecuteDeleteAsync(ct);
        }catch(OperationCanceledException)when(ct.IsCancellationRequested){break;}catch(Exception ex){logger.LogWarning(ex,"Realtime dispatch deferred; committed invalidations will retry.");}
    }
}
