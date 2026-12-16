using System.Security.Claims;
using System.Threading.RateLimiting;
using Microsoft.AspNetCore.Authentication.BearerToken;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
using SportMatchAPI.Data;

var builder = WebApplication.CreateBuilder(args);
// Test processes must fail closed if their effective connection is not the requested isolated database.
if(builder.Configuration["Testing:ExpectedDatabase"] is {Length:>0} testDatabase) {
    var actual=new Microsoft.Data.SqlClient.SqlConnectionStringBuilder(builder.Configuration.GetConnectionString("SportMatchDb")).InitialCatalog;
    if(!testDatabase.StartsWith("SportMatchPaymentChecks_",StringComparison.Ordinal)||actual!=testDatabase)
        throw new InvalidOperationException("Isolated database guard rejected the configured connection.");
}

builder.Services.AddControllers();
builder.Services.AddSingleton<IFirebaseIdentityVerifier,FirebaseIdentityVerifier>();
builder.Services.AddScoped<FirebaseAccountService>();
builder.Services.AddSingleton<IFirebaseSessionState>(s=>(FirebaseIdentityVerifier)s.GetRequiredService<IFirebaseIdentityVerifier>());
builder.Services.AddScoped<ApiSessions>();
builder.Services.AddSingleton(TimeProvider.System);
builder.Services.AddSingleton<FirebaseLinkTickets>();
builder.Services.AddScoped<FirebaseLinkService>();
builder.Services.AddDataProtection();
builder.Services.AddSingleton<PushSecrets>();
builder.Services.AddSingleton<IPushSender,FcmSender>();
builder.Services.AddHttpClient("fcm",client=>client.Timeout=TimeSpan.FromSeconds(15));
builder.Services.AddHostedService<PushWorker>();
builder.Services.AddSignalR(options => options.EnableDetailedErrors=false);
builder.Services.AddSingleton<LiveSessions>();
builder.Services.AddHostedService<LiveDispatcher>();
builder.Services.AddHostedService<CommunicationReminderWorker>();
builder.Services.AddHostedService<SocialExpiryWorker>();
builder.Services.AddHostedService<TournamentExpiryWorker>();
builder.Services.AddOpenApi();
builder.Services.AddProblemDetails();
builder.Services.AddSingleton<IMediaStore,LocalMediaStore>();
builder.Services.AddSingleton<BookingProofStore>();
builder.Services.AddRateLimiter(options=>options.AddPolicy("upload",context=>RateLimitPartition.GetFixedWindowLimiter(context.User.FindFirstValue(ClaimTypes.NameIdentifier)??context.Connection.RemoteIpAddress?.ToString()??"unknown",_=>new FixedWindowRateLimiterOptions{PermitLimit=20,Window=TimeSpan.FromMinutes(1),QueueLimit=0})));
builder.Services.AddDbContext<SportMatchDbContext>(options => {
    var connection = builder.Configuration.GetConnectionString("SportMatchDb");
    if (string.IsNullOrWhiteSpace(connection))
        throw new InvalidOperationException("Configure ConnectionStrings:SportMatchDb before using database endpoints.");
    options.UseSqlServer(connection);
});
builder.Services.AddScoped<IPasswordHasher<ApiUser>, PasswordHasher<ApiUser>>();
builder.Services.AddAuthentication(BearerTokenDefaults.AuthenticationScheme)
    .AddBearerToken(options => options.BearerTokenExpiration = TimeSpan.FromHours(2));
builder.Services.AddAuthorization();
builder.Services.AddRateLimiter(options => {
    options.RejectionStatusCode = StatusCodes.Status429TooManyRequests;
    options.AddPolicy("login", context => RateLimitPartition.GetFixedWindowLimiter(
        context.Connection.RemoteIpAddress?.ToString() ?? "unknown",
        _ => new FixedWindowRateLimiterOptions {
            PermitLimit = 10, Window = TimeSpan.FromMinutes(1), QueueLimit = 0,
        }));
});
builder.Services.AddRateLimiter(options=>{
    options.AddPolicy("account",context=>RateLimitPartition.GetFixedWindowLimiter(
        (context.User.FindFirstValue(ClaimTypes.NameIdentifier)??context.Connection.RemoteIpAddress?.ToString()??"unknown")+":"+context.Request.Path.Value,
        _=>new FixedWindowRateLimiterOptions{PermitLimit=10,Window=TimeSpan.FromMinutes(1),QueueLimit=0}));
});
builder.Services.AddRateLimiter(o=>o.AddPolicy("session-refresh",c=>RateLimitPartition.GetFixedWindowLimiter(c.Connection.RemoteIpAddress?.ToString()??"unknown",_=>new FixedWindowRateLimiterOptions{PermitLimit=60,Window=TimeSpan.FromMinutes(1),QueueLimit=0})));
var app = builder.Build();
app.UseExceptionHandler();
if (app.Environment.IsDevelopment()) app.MapOpenApi();
var allowLabHttp = app.Environment.IsDevelopment() &&
    app.Configuration.GetValue<bool>("Development:AllowLabHttp");
if (!allowLabHttp) app.UseHttpsRedirection();
// Some SignalR native transports send the opaque bearer as access_token. Accept it only here.
app.Use(async (context,next) => {
    if(context.Request.Path.StartsWithSegments("/hubs/updates") &&
       !context.Request.Headers.ContainsKey("Authorization") &&
       context.Request.Query.TryGetValue("access_token",out var token) &&
       token.Count==1 && token[0] is {Length: >0 and <=8192})
        context.Request.Headers.Authorization="Bearer "+token[0];
    await next(context);
});
app.UseAuthentication();
app.Use(async (context, next) => {
    if (context.User.Identity?.IsAuthenticated == true)
    {
        if(context.User.FindFirstValue("session_id") is string sessionId){
          try{if(!Guid.TryParse(sessionId,out var sid)||!await context.RequestServices.GetRequiredService<ApiSessions>().Valid(sid,context.RequestAborted)){context.Response.StatusCode=401;return;}}
          catch(FirebaseLoginFailure e){context.Response.StatusCode=e.Status;await context.Response.WriteAsJsonAsync(new{code=e.Code,message=e.Message});return;}
        }
        var raw = context.User.FindFirstValue(ClaimTypes.NameIdentifier);
        if (!Guid.TryParse(raw, out var id)) { context.Response.StatusCode = 401; return; }
        var db = context.RequestServices.GetRequiredService<SportMatchDbContext>();
        var role = context.User.FindFirstValue(ClaimTypes.Role);
        var authVersion=int.TryParse(context.User.FindFirstValue("auth_version"),out var av)?av:0;
        if (!await db.Users.AnyAsync(u => u.Id == id && u.Active && u.Role == role && u.SecurityVersion==authVersion, context.RequestAborted) ||
            role=="employee" && !await db.StaffProfiles.AnyAsync(s=>s.UserId==id&&db.Users.Any(o=>o.Id==s.OwnerId&&o.Active),context.RequestAborted))
        { context.Response.StatusCode = 401; return; }
    }
    await next(context);
});
app.UseAuthorization();
app.UseRateLimiter();
app.MapGet("/health", () => Results.Ok(new { status = "ok", service = "SportMatchAPI" }));
if (app.Environment.IsDevelopment())
{
    app.MapGet("/health/database", async (CancellationToken ct) => {
        var connection = app.Configuration.GetConnectionString("SportMatchDb");
        if (string.IsNullOrWhiteSpace(connection))
            return Results.Json(new { status = "missing_configuration" }, statusCode: 503);
        try {
            await using var scope = app.Services.CreateAsyncScope();
            var db = scope.ServiceProvider.GetRequiredService<SportMatchDbContext>();
            var ready = await db.Database.CanConnectAsync(ct);
            var migrated = ready && !(await db.Database.GetPendingMigrationsAsync(ct)).Any();
            return Results.Json(new { status = migrated ? "ready" : "not_ready" }, statusCode: migrated ? 200 : 503);
        } catch {
            return Results.Json(new { status = "not_ready" }, statusCode: 503);
        }
    });
}
app.MapControllers();
app.MapHub<UpdatesHub>("/hubs/updates",options => options.CloseOnAuthenticationExpiration=true);
if (args.Contains("--seed-demo=true"))
{
    if (!app.Environment.IsDevelopment()) throw new InvalidOperationException("Demo seeding is development-only.");
    await using var scope = app.Services.CreateAsyncScope();
    var db = scope.ServiceProvider.GetRequiredService<SportMatchDbContext>();
    await DemoSeeder.SeedAsync(db, scope.ServiceProvider.GetRequiredService<IPasswordHasher<ApiUser>>());
    return;
}
if (args.Contains("--seed-engagement=true"))
{
    if (!app.Environment.IsDevelopment()) throw new InvalidOperationException("Demo seeding is development-only.");
    await using var scope = app.Services.CreateAsyncScope();
    await EngagementSeeder.SeedAsync(scope.ServiceProvider.GetRequiredService<SportMatchDbContext>());
    return;
}
if (args.Contains("--test-communication=true"))
{
    if (!app.Environment.IsDevelopment()) throw new InvalidOperationException("SQL tests are development-only.");
    await using var scope=app.Services.CreateAsyncScope();
    await CommunicationSqlTests.Run(scope.ServiceProvider.GetRequiredService<SportMatchDbContext>());
    return;
}
if (args.Contains("--test-realtime=true"))
{
    if (!app.Environment.IsDevelopment()) throw new InvalidOperationException("SQL tests are development-only.");
    await using var scope=app.Services.CreateAsyncScope();
    await RealtimeSqlTests.Run(scope.ServiceProvider.GetRequiredService<SportMatchDbContext>());
    return;
}
if (args.Contains("--test-push=true"))
{
    if (!app.Environment.IsDevelopment()) throw new InvalidOperationException("SQL tests are development-only.");
    await using var scope=app.Services.CreateAsyncScope();
    await PushSqlTests.Run(scope.ServiceProvider.GetRequiredService<SportMatchDbContext>(),scope.ServiceProvider.GetRequiredService<PushSecrets>());
    return;
}
if (args.Contains("--test-firebase-auth=true"))
{
    if (!app.Environment.IsDevelopment()) throw new InvalidOperationException("SQL tests are development-only.");
    await using var scope=app.Services.CreateAsyncScope();
    await FirebaseAccountSqlTests.Run(scope.ServiceProvider.GetRequiredService<SportMatchDbContext>());
    return;
}
if (args.Contains("--test-firebase-link=true"))
{
    if (!app.Environment.IsDevelopment()) throw new InvalidOperationException("SQL tests are development-only.");
    await using var scope=app.Services.CreateAsyncScope();
    await FirebaseLinkSqlTests.Run(scope.ServiceProvider.GetRequiredService<SportMatchDbContext>());
    return;
}
if (args.Contains("--test-firebase-password-link=true")) {
 if(!app.Environment.IsDevelopment()) throw new InvalidOperationException("Development only");
 await using var scope=app.Services.CreateAsyncScope();
 await FirebasePasswordLinkSqlTests.Run(scope.ServiceProvider.GetRequiredService<SportMatchDbContext>());
 return;
}
if(args.Contains("--test-session-lifecycle=true")){ if(!app.Environment.IsDevelopment())throw new InvalidOperationException("Development only"); await using var scope=app.Services.CreateAsyncScope(); await SessionSqlTests.Run(scope.ServiceProvider.GetRequiredService<SportMatchDbContext>(),scope.ServiceProvider.GetRequiredService<Microsoft.Extensions.Options.IOptionsMonitor<BearerTokenOptions>>());return; }
app.Run();



