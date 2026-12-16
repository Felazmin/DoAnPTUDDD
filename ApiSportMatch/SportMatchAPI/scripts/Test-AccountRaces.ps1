param([string]$BaseUrl='http://localhost:5006')
$ErrorActionPreference='Stop';$script:checks=0;$fixture=$null
function Check($Ok,[string]$Label){if(!$Ok){throw "FAIL $Label"};$script:checks++;Write-Output "PASS $Label"}
function Code{[Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(20))}
function Call($Method,$Path,$Body=$null,$Token=''){$p=@{Method=$Method;Uri="$BaseUrl$Path";SkipHttpErrorCheck=$true;TimeoutSec=30};if($Token){$p.Headers=@{Authorization="Bearer $Token"}};if($Body){$p.Body=$Body|ConvertTo-Json -Depth 8 -Compress;$p.ContentType='application/json; charset=utf-8'};$r=Invoke-WebRequest @p;@{Status=[int]$r.StatusCode;Data=($r.Content|ConvertFrom-Json)}}
function Race($Path,$Bodies,$Token=''){
  $send={param($Url,$Body,$Token) $p=@{Uri=$Url;Method='POST';Body=$Body;ContentType='application/json; charset=utf-8';SkipHttpErrorCheck=$true;TimeoutSec=30};if($Token){$p.Headers=@{Authorization="Bearer $Token"}};$r=Invoke-WebRequest @p;@{Status=[int]$r.StatusCode;Data=($r.Content|ConvertFrom-Json);Input=($Body|ConvertFrom-Json)}}
  $jobs=@(foreach($body in $Bodies){Start-ThreadJob -ScriptBlock $send -ArgumentList "$BaseUrl$Path",($body|ConvertTo-Json -Compress),$Token});$results=@($jobs|Wait-Job|Receive-Job);$jobs|Remove-Job;return $results
}
$email="race.$([guid]::NewGuid().ToString('N'))@example.demo";$oldCode=Code
$base=@{name='Kiểm thử tài khoản API song song';identifier=$email;password='Demo1234';consent=$true;recoveryCode=$oldCode}
$one=@{}+$base;$one.requestId=[guid]::NewGuid().ToString();$two=@{}+$base;$two.requestId=[guid]::NewGuid().ToString()
try{
  $results=Race '/api/auth/register' @($one,$two)
  Check (@($results|Where-Object Status -eq 201).Count-eq1-and@($results|Where-Object Status -eq 409).Count-eq1) 'concurrent duplicate registration creates exactly one account'
  $fixture=($results|Where-Object Status -eq 201).Data.id
  $token=(Call POST '/api/auth/login' @{identifier=$email;password='Demo1234'}).Data.accessToken
  $me=(Call GET '/api/auth/me' $null $token).Data
  $profile=@{revision=$me.revision;name='Kiểm thử tài khoản API đã sửa';phone=$null;email=$email;birthYear=2004}
  Check ((Call PUT '/api/auth/profile' $profile $token).Status-eq200) 'profile change preserves account while racing registration was serialized'
  Check ((Call PUT '/api/auth/profile' $profile $token).Status-eq409) 'old profile version cannot overwrite successful change'
  $a=@{requestId=[guid]::NewGuid().ToString();identifier=$email;recoveryCode=$oldCode;newPassword='RaceFirst1234';newRecoveryCode=(Code)}
  $b=@{requestId=[guid]::NewGuid().ToString();identifier=$email;recoveryCode=$oldCode;newPassword='RaceSecond1234';newRecoveryCode=(Code)}
  $results=Race '/api/auth/reset-password' @($a,$b)
  Check (@($results|Where-Object Status -eq 200).Count-eq1-and@($results|Where-Object Status -eq 400).Count-eq1) 'two concurrent resets consume private code exactly once'
  $winner=($results|Where-Object Status -eq 200).Input
  Check ((Call POST '/api/auth/reset-password' $winner).Status-eq200) 'winning reset request remains safely replayable'
  Check ((Call GET '/api/auth/me' $null $token).Status-eq401) 'concurrent reset invalidates previous login'
  $token=(Call POST '/api/auth/login' @{identifier=$email;password=$winner.newPassword}).Data.accessToken
  Check ((Call GET '/api/auth/me' $null $token).Data.id-eq$fixture) 'winning reset password logs into original account'
  $formatted=($winner.newRecoveryCode -split '(.{10})'|Where-Object {$_}) -join "- `n"
  $last=@{requestId=[guid]::NewGuid().ToString();identifier=$email;recoveryCode=$formatted;newPassword='RaceFinal1234';newRecoveryCode=(Code)}
  Check ((Call POST '/api/auth/reset-password' $last).Status-eq200) 'recovery code accepts copied whitespace and separators'
}finally{if($fixture){$id=[guid]$fixture;$query="SET NOCOUNT ON; UPDATE Users SET Active=0,SecurityVersion=SecurityVersion+1 WHERE Id='$id' AND Role='customer' AND DisplayName LIKE N'Kiểm thử tài khoản API%';";$null=sqlcmd -S DESKTOP-APOS0VF -E -C -d SportMatchDb -Q $query -b}}
Write-Output "Completed $script:checks account race/normalization checks; fixture retained inactive."
