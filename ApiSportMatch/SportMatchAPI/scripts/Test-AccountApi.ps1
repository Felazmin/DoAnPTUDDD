param([string]$BaseUrl='http://localhost:5006',[switch]$SqlFixture,[string]$SqlServer='lpc:(local)')
$ErrorActionPreference='Stop';$script:checks=0;$created=@()
function Call([string]$Method,[string]$Path,$Body=$null,[string]$Token=''){
  $p=@{Method=$Method;Uri="$BaseUrl$Path";SkipHttpErrorCheck=$true;TimeoutSec=30};if($Token){$p.Headers=@{Authorization="Bearer $Token"}}
  if($null-ne$Body){$p.Body=ConvertTo-Json -InputObject $Body -Depth 12 -Compress;$p.ContentType='application/json; charset=utf-8'}
  for($attempt=0;$attempt-lt4;$attempt++){$r=Invoke-WebRequest @p;if([int]$r.StatusCode-ne429){break};Write-Output 'Waiting for account rate-limit window...'|Out-Host;Start-Sleep -Seconds 22}
  $d=$null;if($r.Content){try{$d=ConvertFrom-Json -InputObject $r.Content}catch{}};@{Status=[int]$r.StatusCode;Data=$d}
}
function Check($Ok,[string]$Label){if(!$Ok){throw "FAIL $Label"};$script:checks++;Write-Output "PASS $Label"}
function Code{[Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(20))}
function Login($Id,$Password){$r=Call POST '/api/auth/login' @{identifier=$Id;password=$Password};if($r.Status-ne200){throw "Login failed $($r.Status)"};$r.Data.accessToken}
function Me($Token){(Call GET '/api/auth/me' $null $Token).Data}
$suffix=[guid]::NewGuid().ToString('N');$id=[guid]::NewGuid().ToString();$email="account.$suffix@example.demo";$code=Code
$registration=@{requestId=$id;name='Kiểm thử tài khoản API';identifier=$email;password='Demo1234';recoveryCode=$code;consent=$true;role='owner'}
try{
  $bad=@{}+$registration;$bad.consent=$false;Check ((Call POST '/api/auth/register' $bad).Status-eq400) 'registration requires consent'
  $bad=@{}+$registration;$bad.password='abcdefgh';Check ((Call POST '/api/auth/register' $bad).Status-eq400) 'password requires letters and digits'
  $bad=@{}+$registration;$bad.identifier='invalid';Check ((Call POST '/api/auth/register' $bad).Status-eq400) 'invalid identifier rejected'
  $bad=@{}+$registration;$bad.recoveryCode='123456';Check ((Call POST '/api/auth/register' $bad).Status-eq400) 'demo OTP cannot become recovery code'
  $r=Call POST '/api/auth/register' $registration;Check ($r.Status-eq201-and$r.Data.id-eq$id-and$r.Data.role-eq'customer') 'registration creates customer and ignores injected owner role';$created+=$id
  Check ($r.Data.recoveryConfigured-and!$r.Data.contactVerified-and!$r.Data.PSObject.Properties['passwordHash']-and!$r.Data.PSObject.Properties['recoveryHash']) 'response exposes status but no secrets or false verification'
  Check ((Call POST '/api/auth/register' $registration).Status-eq200) 'same registration retry idempotent'
  $bad=@{}+$registration;$bad.name='Nội dung khác';Check ((Call POST '/api/auth/register' $bad).Status-eq409) 'same request ID cannot overwrite registration'
  $bad=@{}+$registration;$bad.requestId=[guid]::NewGuid().ToString();$bad.identifier=$email.ToUpperInvariant();Check ((Call POST '/api/auth/register' $bad).Status-eq409) 'case insensitive duplicate identifier rejected'
  $token=Login $email 'Demo1234';$token2=Login $email 'Demo1234';$me=Me $token
  Check ($me.id-eq$id-and$me.email-eq$email-and$me.registeredAt-and$me.revision) 'new account logs in with durable profile'
  $phone='09'+(Get-Random -Minimum 10000000 -Maximum 99999999)
  $profile=@{revision=$me.revision;name='Kiểm thử tài khoản API cập nhật';phone=$phone;email=$email;birthYear=2006}
  Check ((Call PUT '/api/auth/profile' $profile).Status-eq401) 'anonymous profile write rejected'
  $bad=@{}+$profile;$bad.phone='1234';Check ((Call PUT '/api/auth/profile' $bad $token).Status-eq400) 'invalid contact phone rejected'
  $bad=@{}+$profile;$bad.birthYear=2100;Check ((Call PUT '/api/auth/profile' $bad $token).Status-eq400) 'future birth year rejected'
  $saved=Call PUT '/api/auth/profile' $profile $token;Check ($saved.Status-eq200-and$saved.Data.id-eq$id-and$saved.Data.identifier-eq$email-and$saved.Data.phone-eq$phone) 'profile update keeps stable identity'
  Check ((Call PUT '/api/auth/profile' $profile $token2).Status-eq409) 'second device cannot overwrite stale profile'
  Check ((Me $token2).displayName-eq$profile.name) 'second session sees server profile change'
  $alias=Login $phone 'Demo1234';Check ((Me $alias).id-eq$id) 'contact phone login maps to same account'
  $revision=$saved.Data.revision
  $bad=@{}+$profile;$bad.revision=$revision;$bad.phone='0901234567';Check ((Call PUT '/api/auth/profile' $bad $token).Status-eq409) 'cannot take another accounts phone'
  Check ((Call POST '/api/auth/change-password' @{currentPassword='Wrong1234';newPassword='Changed1234'} $token).Status-eq400) 'changing password requires current password'
  Check ((Call POST '/api/auth/change-password' @{currentPassword='Demo1234';newPassword='Changed1234'} $token).Status-eq200) 'password changes on server'
  Check ((Call GET '/api/auth/me' $null $token).Status-eq401-and(Call GET '/api/auth/me' $null $token2).Status-eq401) 'password change invalidates both device sessions'
  $token=Login $email 'Changed1234';Check ((Me $token).id-eq$id) 'new password preserves account identity'
  $nextCode=Code;$reset=@{requestId=[guid]::NewGuid().ToString();identifier=$email;recoveryCode=$code;newPassword='Recovered1234';newRecoveryCode=$nextCode}
  $wrong=@{}+$reset;$wrong.recoveryCode=Code;$unknown=@{}+$wrong;$unknown.identifier="unknown.$suffix@example.demo"
  $wrongResponse=Call POST '/api/auth/reset-password' $wrong;$unknownResponse=Call POST '/api/auth/reset-password' $unknown
  Check ($wrongResponse.Status-eq400-and$unknownResponse.Status-eq400-and$wrongResponse.Data.message-eq$unknownResponse.Data.message) 'unknown account and wrong code use same failure response'
  Check ((Call POST '/api/auth/reset-password' $reset).Status-eq200) 'private recovery code resets password'
  Check ((Call POST '/api/auth/reset-password' $reset).Status-eq200) 'lost reset response can replay same request safely'
  Check ((Call GET '/api/auth/me' $null $token).Status-eq401) 'recovery invalidates previous session'
  $wrong=@{}+$reset;$wrong.requestId=[guid]::NewGuid().ToString();Check ((Call POST '/api/auth/reset-password' $wrong).Status-eq400) 'used recovery code cannot reset again with new request'
  $token=Login $email 'Recovered1234';$me=Me $token;$thirdCode=Code
  Check ((Call POST '/api/auth/recovery-code' @{currentPassword='Wrong1234';newRecoveryCode=$thirdCode;revision=$me.revision} $token).Status-eq400) 'new recovery code requires current password'
  $issue=@{currentPassword='Recovered1234';newRecoveryCode=$thirdCode;revision=$me.revision};$issued=Call POST '/api/auth/recovery-code' $issue $token
  Check ($issued.Status-eq200-and$issued.Data.recoveryConfigured) 'authenticated user rotates recovery code'
  Check ((Call POST '/api/auth/recovery-code' $issue $token).Status-eq200) 'code generation retry idempotent'
  $wrong=@{}+$reset;$wrong.requestId=[guid]::NewGuid().ToString();$wrong.recoveryCode=$nextCode;$wrong.newRecoveryCode=Code
  Check ((Call POST '/api/auth/reset-password' $wrong).Status-eq400) 'rotated out recovery code no longer works'
  $reset2=@{requestId=[guid]::NewGuid().ToString();identifier=$phone;recoveryCode=$thirdCode;newPassword='FinalDemo1234';newRecoveryCode=(Code)}
  Check ((Call POST '/api/auth/reset-password' $reset2).Status-eq200) 'new recovery code works using phone alias'
  $token=Login $email 'FinalDemo1234';Check ((Me $token).displayName-eq$profile.name) 'recovery preserves profile'
  # Repeated valid-length incorrect codes lock the account recovery flow, not normal login.
  $locked=@{}+$reset2;$locked.requestId=[guid]::NewGuid().ToString();$locked.recoveryCode=Code
  for($i=0;$i-lt5;$i++){$null=Call POST '/api/auth/reset-password' $locked}
  $locked.recoveryCode=$reset2.newRecoveryCode;$locked.newRecoveryCode=Code
  $r=Call POST '/api/auth/reset-password' $locked;Check ($r.Status-eq400-and$r.Data.message.Contains('15 phút')) 'five incorrect codes temporarily lock recovery'
  Check ((Me $token).id-eq$id) 'recovery lock does not destroy current legitimate session'
  if($SqlFixture){
    $sqlId=[guid]$id
    $query="SET NOCOUNT ON; IF NOT EXISTS(SELECT 1 FROM Users WHERE Id='$sqlId' AND LEN(RecoveryHash)=64 AND RecoveryHash NOT LIKE '%-%' AND LEN(PasswordHash)>64 AND SecurityVersion=3) THROW 51020,'Account secret storage assertion failed',1;"
    $null=sqlcmd -S $SqlServer -E -C -I -d SportMatchDb -Q $query -b;if($LASTEXITCODE-ne0){throw 'SQL account assertion failed'}
    Check $true 'SQL stores recovery hash and versioned password changes'
  }
}finally{
  if($SqlFixture){foreach($fixture in $created){$safe=[guid]$fixture;$query="SET NOCOUNT ON; UPDATE Users SET Active=0,SecurityVersion=SecurityVersion+1 WHERE Id='$safe' AND Role='customer' AND DisplayName LIKE N'Kiểm thử tài khoản API%';";$null=sqlcmd -S $SqlServer -E -C -I -d SportMatchDb -Q $query -b}}
}
Write-Output "Completed $script:checks account API checks. Isolated fixture accounts retained inactive with -SqlFixture."
