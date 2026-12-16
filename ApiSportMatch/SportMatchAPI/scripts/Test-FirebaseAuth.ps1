param([string]$BaseUrl='http://127.0.0.1:5007')
$ErrorActionPreference='Stop';$script:checks=0
function Check($ok,$label){if(!$ok){throw "FAIL $label"};$script:checks++;Write-Output "PASS $label"}
function Api($method,$path,$body=$null,$token=''){
 $requestOptions=@{Method=$method;Uri="$BaseUrl$path";SkipHttpErrorCheck=$true;TimeoutSec=40}
 if($token){$requestOptions.Headers=@{Authorization="Bearer $token"}}
 if($null-ne$body){$requestOptions.Body=$body|ConvertTo-Json -Depth 8 -Compress;$requestOptions.ContentType='application/json; charset=utf-8'}
 $r=Invoke-WebRequest @requestOptions;$data=$null;if($r.Content){try{$data=$r.Content|ConvertFrom-Json}catch{}}
 @{Status=[int]$r.StatusCode;Data=$data;Raw=$r.Content}
}
$config=Api GET '/api/auth/firebase/config'
Check ($config.Status-eq200-and$config.Data.enabled-and$config.Data.provider-eq'google.com') 'real server Firebase configuration loads'
Check ($config.Raw-notmatch'private_key|CredentialsPath|PasswordHash|TokenCipher|ConnectionStrings') 'public configuration exposes no private key or database details'
Check ((Api POST '/api/auth/firebase' @{}).Status-eq400) 'missing ID token rejected'
$invalid=Api POST '/api/auth/firebase' @{idToken='not-a-real-firebase-id-token';consent=$true;name='Kiểm thử';phone='0901234567';role='admin'}
Check ($invalid.Status-eq401-and$invalid.Data.code-eq'firebase_invalid_token') 'real Admin SDK rejects unsigned token and role injection'
Check ((Api POST '/api/auth/firebase' @{idToken=('x'*16385)}).Status-eq400) 'oversized ID token rejected'
Check ((Api GET '/api/auth/me').Status-eq401) 'Firebase configuration never grants anonymous API access'
$people=@(@{identifier='demo@nvh.vn';role='customer'},@{identifier='owner@nvh.demo';role='owner'},@{identifier='0909000001';role='employee'},@{identifier='admin@nvh.demo';role='admin'})
foreach($person in $people){
 $login=Api POST '/api/auth/login' @{identifier=$person.identifier;password='Demo1234'}
 Check ($login.Status-eq200-and$login.Data.accessToken) ("legacy "+$person.role+" login remains usable")
 $me=Api GET '/api/auth/me' $null $login.Data.accessToken
 Check ($me.Status-eq200-and$me.Data.role-eq$person.role) ("legacy "+$person.role+" keeps SQL role")
}
Write-Output "Completed $script:checks Firebase/legacy HTTP checks. Google account chooser requires user interaction."
