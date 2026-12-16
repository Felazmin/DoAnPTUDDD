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
Check ((Api GET '/api/auth/firebase/link?provider=password').Status-eq401) 'anonymous cannot read Google link status'
Check ((Api POST '/api/auth/firebase/link/authorize' @{provider='password';currentPassword='Demo1234'}).Status-eq401) 'anonymous cannot confirm account password'
Check ((Api POST '/api/auth/firebase/link' @{provider='password';requestId=[guid]::NewGuid();authorization='fake';idToken='fake'}).Status-eq401) 'anonymous cannot link Google'
$people=@(@{identifier='demo@nvh.vn';role='customer'},@{identifier='owner@nvh.demo';role='owner'},@{identifier='0909000001';role='employee'},@{identifier='admin@nvh.demo';role='admin'})
$first=$null;$firstProof=$null
foreach($person in $people){
 $login=Api POST '/api/auth/login' @{identifier=$person.identifier;password='Demo1234'}
 Check ($login.Status-eq200-and$login.Data.accessToken) ("existing "+$person.role+" login still works")
 $token=$login.Data.accessToken
 $state=Api GET '/api/auth/firebase/link?provider=password' $null $token
 Check ($state.Status-eq200-and$state.Data.enabled-and$state.Data.hasLocalPassword) ($person.role+' can read own link status')
 Check ($state.Raw-notmatch'private_key|IdToken|"uid"|PasswordHash|authorization|CredentialsPath|ConnectionStrings') ($person.role+' link status contains no credentials')
 if($state.Data.linked){Write-Output ('SKIP mutations for already linked '+$person.role);continue}
 $bad=Api POST '/api/auth/firebase/link/authorize' @{provider='password';currentPassword='not-correct-password'} $token
 Check ($bad.Status-eq400-and$bad.Data.code-eq'password_invalid') ($person.role+' wrong password cannot issue proof')
 $proof=Api POST '/api/auth/firebase/link/authorize' @{provider='password';currentPassword='Demo1234'} $token
 Check ($proof.Status-eq200-and$proof.Data.authorization-and$proof.Data.projectId-and([DateTimeOffset]$proof.Data.expiresAt)-gt[DateTimeOffset]::UtcNow) ($person.role+' password confirmation issues short-lived proof')
 if($null-eq$first){$first=$token;$firstProof=$proof.Data.authorization}
 else {
   $cross=Api POST '/api/auth/firebase/link' @{provider='password';requestId=[guid]::NewGuid();authorization=$firstProof;idToken='not-real'} $token
   Check ($cross.Status-eq403-and$cross.Data.code-eq'link_actor_mismatch') ($person.role+' cannot use another SQL account proof')
 }
 $invalid=Api POST '/api/auth/firebase/link' @{provider='password';requestId=[guid]::NewGuid();authorization=$proof.Data.authorization;idToken='not-a-real-firebase-id-token';role='admin'} $token
 Check ($invalid.Status-eq401-and$invalid.Data.code-eq'firebase_invalid_token') ($person.role+' real Admin SDK rejects invalid Google token')
 $after=Api GET '/api/auth/firebase/link?provider=password' $null $token
 Check ($after.Status-eq200-and!$after.Data.linked) ($person.role+' failed link leaves SQL session and link state unchanged')
}
if($first){
 $bad=Api POST '/api/auth/firebase/link' @{provider='password';requestId=[guid]::NewGuid();authorization='tampered';idToken='fake'} $first
 Check ($bad.Status-eq409-and$bad.Data.code-eq'link_authorization_expired') 'tampered password proof rejected before token exchange'
 $empty=Api POST '/api/auth/firebase/link' @{provider='password';requestId=[guid]::Empty;authorization=$firstProof;idToken='fake'} $first
 Check ($empty.Status-eq400) 'empty retry UUID rejected'
}
Write-Output "Completed $script:checks Email migration HTTP checks. No real Firebase email or account migration was used."
