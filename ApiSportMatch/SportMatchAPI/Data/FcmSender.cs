using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using System.Text.RegularExpressions;
using Google.Apis.Auth.OAuth2;
namespace SportMatchAPI.Data;

public sealed record PushResult(string Outcome,string Code="",int? RetrySeconds=null);
public sealed record PushEnvelope(string Token,Guid NoticeId,Guid BindingId,int TtlSeconds);
public interface IPushSender {bool Ready {get;} string ProjectId {get;} Task<PushResult> Send(PushEnvelope message,CancellationToken ct);}
public sealed class FcmSender(IConfiguration config,IHttpClientFactory clients):IPushSender {
    GoogleCredential? _credential;
    public string ProjectId=>config["Push:ProjectId"]??"";
    string? Path=>config["Push:CredentialsPath"]??Environment.GetEnvironmentVariable("GOOGLE_APPLICATION_CREDENTIALS");
    public bool Ready {get {
        if(!config.GetValue<bool>("Push:Enabled")||!Regex.IsMatch(ProjectId,"^[a-z][a-z0-9-]{4,62}$")||!System.IO.File.Exists(Path))return false;
        try{Credential();return true;}catch(Exception){return false;}
    }}
    GoogleCredential Credential(){
        if(_credential!=null)return _credential;
        using var json=JsonDocument.Parse(System.IO.File.ReadAllText(Path!));
        if(json.RootElement.GetProperty("type").GetString()!="service_account"||json.RootElement.GetProperty("project_id").GetString()!=ProjectId)throw new InvalidDataException("Firebase credential project mismatch.");
        var typed=CredentialFactory.FromFile<ServiceAccountCredential>(Path!);
        return _credential=GoogleCredential.FromServiceAccountCredential(typed).CreateScoped("https://www.googleapis.com/auth/firebase.messaging");
    }
    // Generic tray text: private content is fetched only after account/binding checks in the app.
    public static object Payload(PushEnvelope e)=>new{message=new{
        fid=e.Token,notification=new{title="SportMatch",body="Bạn có thông báo mới. Mở ứng dụng để xem chi tiết."},
        data=new Dictionary<string,string>{{"kind","sportmatch_notice"},{"noticeId",e.NoticeId.ToString()},{"bindingId",e.BindingId.ToString()}},
        android=new{priority="HIGH",ttl=$"{Math.Clamp(e.TtlSeconds,1,600)}s",notification=new{channel_id="sportmatch_updates",tag="sportmatch:"+e.NoticeId.ToString("N"),icon="ic_booking_notification",visibility="PRIVATE"}}
    }};
    public async Task<PushResult> Send(PushEnvelope e,CancellationToken ct){
        if(!Ready)return new("retry","not_configured",60);
        try{
            var bearer=await Credential().UnderlyingCredential.GetAccessTokenForRequestAsync(cancellationToken:ct);
            using var request=new HttpRequestMessage(HttpMethod.Post,$"https://fcm.googleapis.com/v1/projects/{ProjectId}/messages:send");
            request.Headers.Authorization=new AuthenticationHeaderValue("Bearer",bearer);request.Content=JsonContent.Create(Payload(e));
            using var response=await clients.CreateClient("fcm").SendAsync(request,ct);
            if(response.IsSuccessStatusCode)return new("sent");
            var code="provider_error";
            try{using var json=JsonDocument.Parse(await response.Content.ReadAsStringAsync(ct));if(json.RootElement.TryGetProperty("error",out var err)&&err.TryGetProperty("details",out var details))foreach(var d in details.EnumerateArray())if(d.TryGetProperty("errorCode",out var ec))code=ec.GetString()??code;}catch(JsonException){}
            if(code=="UNREGISTERED")return new("invalid","unregistered");
            if(response.StatusCode is HttpStatusCode.TooManyRequests or HttpStatusCode.ServiceUnavailable or HttpStatusCode.InternalServerError){
                var delay=response.Headers.RetryAfter?.Delta?.TotalSeconds??(response.Headers.RetryAfter?.Date-DateTimeOffset.UtcNow)?.TotalSeconds;
                return new("retry","provider_busy",delay.HasValue?(int)Math.Clamp(delay.Value,1,600):null);
            }
            return new("failed",response.StatusCode is HttpStatusCode.Unauthorized or HttpStatusCode.Forbidden?"provider_auth":"provider_rejected");
        }catch(OperationCanceledException)when(!ct.IsCancellationRequested){return new("retry","timeout");}
        catch(HttpRequestException){return new("retry","network");}
        catch(Exception ex)when(ex is InvalidDataException or JsonException or FormatException or IOException or InvalidOperationException or ArgumentException){return new("retry","credential_error",60);}
        catch(Exception){return new("retry","provider_error",60);}
    }
}
