param([string]$BaseUrl='http://127.0.0.1:5007')
$ErrorActionPreference='Stop';$script:checks=0
function Check($ok,$label){if(!$ok){throw "FAIL $label"};$script:checks++;Write-Output "PASS $label"}
function Api($method,$path,$body=$null,$token=''){
 $p=@{Method=$method;Uri="$BaseUrl$path";SkipHttpErrorCheck=$true;TimeoutSec=30}
 if($token){$p.Headers=@{Authorization="Bearer $token"}}
 if($null-ne$body){$p.Body=$body|ConvertTo-Json -Depth 8 -Compress;$p.ContentType='application/json; charset=utf-8'}
 $r=Invoke-WebRequest @p;$data=$null;if($r.Content){try{$data=$r.Content|ConvertFrom-Json}catch{}}
 @{Status=[int]$r.StatusCode;Data=$data;Raw=$r.Content}
}
Check ((Api GET '/api/push/status').Status-eq401) 'anonymous device status rejected'
Check ((Api GET ('/api/push/notices/'+[guid]::NewGuid())).Status-eq401) 'anonymous private notice rejected'
$login=Api POST '/api/auth/login' @{identifier='demo@nvh.vn';password='Demo1234'}
Check ($login.Status-eq200-and$login.Data.accessToken) 'existing SQL login works without Firebase'
$token=$login.Data.accessToken;$installation=[guid]::NewGuid().ToString()
$status=Api GET "/api/push/status?installationId=$installation" $null $token
Check ($status.Status-eq200-and!$status.Data.ready) 'missing Firebase reports not configured'
Check (!$status.Data.deviceRegistered) 'unknown installation is not registered'
Check ($status.Raw-notmatch'private_key|CredentialsPath|TokenCipher|SecretHash|Password') 'status never exposes server secrets'
$register=Api POST '/api/push/devices' @{requestId=[guid]::NewGuid().ToString();installationId=$installation;secret=('a'*64);token='fake-fid-only-validation';projectId='not-configured'} $token
Check ($register.Status-eq503) 'registration fails honestly while Firebase is unconfigured'
$test=Api POST '/api/push/test' @{requestId=[guid]::NewGuid().ToString()} $token
Check ($test.Status-eq503) 'test push does not report false success'
Check ((Api GET ('/api/push/notices/'+[guid]::NewGuid()) $null $token).Status-eq404) 'unknown notice has no demo fallback'
$proof=Api POST "/api/push/devices/$installation/release" @{secret='bad';bindingId=[guid]::NewGuid().ToString()}
Check ($proof.Status-eq400) 'anonymous release validates installation proof'
Write-Output "Completed $script:checks push HTTP checks. No Firebase cloud delivery was performed."
