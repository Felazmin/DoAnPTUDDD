param([string]$BaseUrl='http://127.0.0.1:5006')
$ErrorActionPreference='Stop';$script:checks=0
function Check($ok,$label){if(!$ok){throw "FAIL $label"};$script:checks++;Write-Output "PASS $label"}
function Api($method,$path,$body=$null,$token=''){
 $requestOptions=@{Method=$method;Uri="$BaseUrl$path";SkipHttpErrorCheck=$true;TimeoutSec=40}
 if($token){$requestOptions.Headers=@{Authorization="Bearer $token"}}
 if($null-ne$body){$requestOptions.Body=$body|ConvertTo-Json -Depth 8 -Compress;$requestOptions.ContentType='application/json; charset=utf-8'}
 $r=Invoke-WebRequest @requestOptions;$data=$null;if($r.Content){try{$data=$r.Content|ConvertFrom-Json}catch{}}
 @{Status=[int]$r.StatusCode;Data=$data;Raw=$r.Content}
}
$id=[guid]::NewGuid();$email="session-http-$($id.ToString('N'))@example.invalid"
$socket=$null
try {
 $register=Api POST '/api/auth/register' @{requestId=$id;name='Kiểm thử phiên';identifier=$email;password='Demo1234';recoveryCode=('A'*40);consent=$true}
 Check ($register.Status-eq201) 'isolated test account created'
 $a=Api POST '/api/auth/login' @{identifier=$email;password='Demo1234'}
 $b=Api POST '/api/auth/login' @{identifier=$email;password='Demo1234'}
 Check ($a.Status-eq200-and$b.Status-eq200-and$a.Data.accessToken-and$a.Data.refreshToken) 'opaque access and private refresh credentials issued'
 Check ($a.Data.expiresIn-eq900) 'access expires in fifteen minutes'
 Check ($a.Data.refreshToken-ne$b.Data.refreshToken) 'two devices receive different session grants'
 Check ((Api GET '/api/auth/me' $null $a.Data.accessToken).Status-eq200) 'new bearer accepted by real authentication middleware'
 $refresh=Api POST '/api/auth/session/refresh' @{refreshToken=$a.Data.refreshToken;role='admin';userId=[guid]::NewGuid()}
 Check ($refresh.Status-eq200-and$refresh.Data.userId-eq$id-and$refresh.Data.role-eq'customer') 'refresh ignores actor and role injection'
 Check ((Api POST '/api/auth/session/refresh' @{refreshToken=$a.Data.refreshToken}).Status-eq200) 'lost refresh response can be retried safely'
 Check ((Api POST '/api/auth/session/refresh' @{refreshToken='tampered'}).Status-eq401) 'tampered resume credential rejected'
 Check ((Api POST '/api/auth/session/logout-all' @{}).Status-eq401) 'anonymous cannot revoke user sessions'
 # Exercise the real hub using an isolated customer's bearer.
 $uri=[uri]($BaseUrl.Replace('http://','ws://').Replace('https://','wss://')+'/hubs/updates?access_token='+[uri]::EscapeDataString($a.Data.accessToken))
 $socket=[System.Net.WebSockets.ClientWebSocket]::new();$cancel=[System.Threading.CancellationTokenSource]::new(10000)
 $socket.ConnectAsync($uri,$cancel.Token).GetAwaiter().GetResult()
 $hello=[Text.Encoding]::UTF8.GetBytes('{"protocol":"json","version":1}'+[char]30)
 $socket.SendAsync([ArraySegment[byte]]::new($hello),[System.Net.WebSockets.WebSocketMessageType]::Text,$true,$cancel.Token).GetAwaiter().GetResult()
 $buffer=New-Object byte[] 4096
 $handshake=$socket.ReceiveAsync([ArraySegment[byte]]::new($buffer),$cancel.Token).GetAwaiter().GetResult()
 Check ($handshake.Count-gt0) 'real SignalR hub accepts device-bound session'
 Check ((Api POST '/api/auth/session/logout' @{refreshToken=$a.Data.refreshToken}).Status-eq200) 'logout current device accepted'
 $closed=$false;$closing=[System.Threading.CancellationTokenSource]::new(8000)
 try {
  while(!$closed){$message=$socket.ReceiveAsync([ArraySegment[byte]]::new($buffer),$closing.Token).GetAwaiter().GetResult();$closed=$message.MessageType-eq[System.Net.WebSockets.WebSocketMessageType]::Close}
 } catch {if(!$closing.IsCancellationRequested){$closed=$true}}
 Check $closed 'revoking device aborts existing SignalR connection'
 Check ((Api GET '/api/auth/me' $null $a.Data.accessToken).Status-eq401) 'revoked access rejected immediately'
 Check ((Api POST '/api/auth/session/refresh' @{refreshToken=$a.Data.refreshToken}).Status-eq401) 'revoked refresh cannot resurrect session'
 Check ((Api GET '/api/auth/me' $null $b.Data.accessToken).Status-eq200) 'other device stays signed in'
 Check ((Api POST '/api/auth/session/logout-all' @{} $b.Data.accessToken).Status-eq200) 'logout all accepted for authenticated actor'
 Check ((Api GET '/api/auth/me' $null $b.Data.accessToken).Status-eq401) 'logout all rejects old access'
 Check ((Api POST '/api/auth/session/refresh' @{refreshToken=$b.Data.refreshToken}).Status-eq401) 'logout all rejects old refresh'
 $c=Api POST '/api/auth/login' @{identifier=$email;password='Demo1234'}
 Check ($c.Status-eq200) 'explicit login can create a fresh session after revocation'
 Check ((Api POST '/api/auth/change-password' @{currentPassword='Demo1234';newPassword='NextDemo1234'} $c.Data.accessToken).Status-eq200) 'password change completes'
 Check ((Api POST '/api/auth/session/refresh' @{refreshToken=$c.Data.refreshToken}).Status-eq401) 'SQL password change invalidates stored resume grant'
 foreach($person in @(@{identifier='owner@nvh.demo';role='owner'},@{identifier='0909000001';role='employee'},@{identifier='admin@nvh.demo';role='admin'})){
  $login=Api POST '/api/auth/login' @{identifier=$person.identifier;password='Demo1234'}
  Check ($login.Status-eq200) ($person.role+' existing login works')
  $renewed=Api POST '/api/auth/session/refresh' @{refreshToken=$login.Data.refreshToken}
  Check ($renewed.Status-eq200-and$renewed.Data.role-eq$person.role) ($person.role+' refresh preserves role')
  [void](Api POST '/api/auth/session/logout' @{refreshToken=$login.Data.refreshToken})
 }
 Write-Output "Completed $script:checks HTTP/SignalR lifecycle checks. No Firebase account or real email was used."
} finally {
 if($socket){$socket.Dispose()}
 # Fixed isolated GUID; never remove existing demo or business accounts.
 $cleanup="DELETE FROM [ApiSession] WHERE [UserId]='$id'; DELETE FROM [LiveChange] WHERE [UserId]='$id'; DELETE FROM [UserNotice] WHERE [RecipientId]='$id'; DELETE FROM [Users] WHERE [Id]='$id';"
 & sqlcmd -S 'lpc:(local)' -E -C -I -d SportMatchDb -b -Q $cleanup *> $null
}
