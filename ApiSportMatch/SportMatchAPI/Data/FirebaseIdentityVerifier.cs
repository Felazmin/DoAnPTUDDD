using System.Text.Json;
using Newtonsoft.Json.Linq;
using FirebaseAdmin;
using FirebaseAdmin.Auth;
using Google.Apis.Auth.OAuth2;
namespace SportMatchAPI.Data;

public sealed record VerifiedFirebaseIdentity(string ProjectId,string Uid,string Email,bool EmailVerified,string Provider,string Name,long? AuthTimeSeconds=null);
public sealed class FirebaseLoginFailure(int status,string code,string message):Exception(message){public int Status=>status;public string Code=>code;}
public interface IFirebaseIdentityVerifier {
    bool Ready {get;} string ProjectId {get;}
    Task<VerifiedFirebaseIdentity> Verify(string token,CancellationToken ct);
}
public sealed class FirebaseIdentityVerifier(IConfiguration config):IFirebaseIdentityVerifier,IFirebaseSessionState,IDisposable {
    readonly object gate=new(); FirebaseApp? app;
    public string ProjectId=>config["FirebaseAuth:ProjectId"]??config["Push:ProjectId"]??"";
    string? CredentialPath=>config["FirebaseAuth:CredentialsPath"]??config["Push:CredentialsPath"]??Environment.GetEnvironmentVariable("GOOGLE_APPLICATION_CREDENTIALS");
    FirebaseAuth Auth(){
        lock(gate){
            if(!config.GetValue<bool>("FirebaseAuth:Enabled"))throw new InvalidOperationException();
            if(app!=null)return FirebaseAuth.GetAuth(app);
            using var json=JsonDocument.Parse(File.ReadAllText(CredentialPath!));
            if(json.RootElement.GetProperty("type").GetString()!="service_account"||json.RootElement.GetProperty("project_id").GetString()!=ProjectId)throw new InvalidDataException();
            var credential=GoogleCredential.FromServiceAccountCredential(CredentialFactory.FromFile<ServiceAccountCredential>(CredentialPath!));
            app=FirebaseApp.Create(new AppOptions{ProjectId=ProjectId,Credential=credential},"SportMatchAuth-"+Guid.NewGuid().ToString("N"));
            return FirebaseAuth.GetAuth(app);
        }
    }
    public bool Ready {get{try{_ = Auth();return true;}catch(Exception){return false;}}}
    public async Task<VerifiedFirebaseIdentity> Verify(string token,CancellationToken ct){
        if(!Ready)throw new FirebaseLoginFailure(503,"firebase_unavailable","Đăng nhập Google hiện chưa sẵn sàng. Vui lòng thử lại sau.");
        try {
            // Includes Firebase user disabled/revocation checks, not just a JWT signature check.
            var verified=await Auth().VerifyIdTokenAsync(token,true,ct);
            if(verified.TenantId!=null)throw new FirebaseLoginFailure(401,"firebase_invalid_token","Không xác minh được tài khoản Google.");
            return ReadVerifiedClaims(ProjectId,verified.Uid,verified.Claims);
        } catch(FirebaseAuthException ex) when(ex.AuthErrorCode is AuthErrorCode.CertificateFetchFailed or AuthErrorCode.UnexpectedResponse || ex.ErrorCode is ErrorCode.PermissionDenied or ErrorCode.Unavailable or ErrorCode.Internal or ErrorCode.ResourceExhausted){
            throw new FirebaseLoginFailure(503,"firebase_unavailable","Chưa kết nối được dịch vụ xác thực. Vui lòng thử lại.");
        } catch(FirebaseAuthException){throw new FirebaseLoginFailure(401,"firebase_invalid_token","Không xác minh được đăng nhập Google. Vui lòng đăng nhập lại.");}
        catch(HttpRequestException){throw new FirebaseLoginFailure(503,"firebase_unavailable","Chưa kết nối được dịch vụ xác thực. Vui lòng thử lại.");}
        catch(ArgumentException){throw new FirebaseLoginFailure(401,"firebase_invalid_token","Không xác minh được đăng nhập Google. Vui lòng đăng nhập lại.");}
    }
    // Firebase Admin uses Newtonsoft for nested claims; do not serialize JObject through System.Text.Json.
    internal static VerifiedFirebaseIdentity ReadVerifiedClaims(string projectId,string uid,IReadOnlyDictionary<string,object> claims){
        var provider="";
        if(claims.TryGetValue("firebase",out var raw)&&raw!=null){
            var data=raw as JObject??JObject.FromObject(raw);
            provider=data.Value<string>("sign_in_provider")??"";
        }
        var email=claims.TryGetValue("email",out var em)?em as string??"":"";
        var emailVerified=claims.TryGetValue("email_verified",out var ev)&&ev is true;
        var name=claims.TryGetValue("name",out var n)?n as string??"":"";
        var authTime=claims.TryGetValue("auth_time",out var t)?t is long l?(long?)l:t is int i?i:null:null;
        return new(projectId,uid,email,emailVerified,provider,name,authTime);
    }
    readonly System.Collections.Concurrent.ConcurrentDictionary<string,(DateTimeOffset Until,bool Value)> sessionCache=new();
    public async Task<bool> Valid(string uid,long authTime,CancellationToken ct){
      var key=uid+":"+authTime;
      if(sessionCache.TryGetValue(key,out var cached)&&cached.Until>DateTimeOffset.UtcNow)return cached.Value;
      try{
        var user=await Auth().GetUserAsync(uid,ct);
        var valid=!user.Disabled&&authTime>=new DateTimeOffset(user.TokensValidAfterTimestamp,TimeSpan.Zero).ToUnixTimeSeconds();
        if(sessionCache.Count>2000)sessionCache.Clear();
        sessionCache[key]=(DateTimeOffset.UtcNow.AddSeconds(60),valid);return valid;
      }catch(FirebaseAuthException e)when(e.AuthErrorCode==AuthErrorCode.UserNotFound){return false;}
      catch(Exception e)when(e is FirebaseAuthException or HttpRequestException or InvalidOperationException){throw new FirebaseLoginFailure(503,"firebase_unavailable","Chưa kiểm tra được phiên Firebase. Vui lòng thử lại.");}
    }
    public async Task Revoke(string uid,CancellationToken ct){
      try{await Auth().RevokeRefreshTokensAsync(uid,ct);sessionCache.Clear();}
      catch(Exception e)when(e is FirebaseAuthException or HttpRequestException or InvalidOperationException){throw new FirebaseLoginFailure(503,"firebase_unavailable","Chưa thu hồi được phiên Firebase. Vui lòng thử lại.");}
    }
    public void Dispose(){lock(gate){app?.Delete();app=null;}}
}
