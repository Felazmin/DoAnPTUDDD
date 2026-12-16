param([string]$BaseUrl='http://localhost:5006')
$ErrorActionPreference='Stop'
function Call($method,$path,$body=$null,$token='') {
 $p=@{Method=$method;Uri="$BaseUrl$path";SkipHttpErrorCheck=$true;TimeoutSec=30};if($token){$p.Headers=@{Authorization="Bearer $token"}};if($null-ne$body){$p.Body=$body|ConvertTo-Json -Depth 5 -Compress;$p.ContentType='application/json; charset=utf-8'}
 $r=Invoke-WebRequest @p;@{Status=[int]$r.StatusCode;Data=($r.Content|ConvertFrom-Json)}
}
$auth=Call POST '/api/auth/login' @{identifier='admin@nvh.demo';password='Demo1234'};if($auth.Status-ne200){throw 'Admin login failed'};$token=$auth.Data.accessToken
$me=(Call GET '/api/auth/me' $null $token).Data
# Preserve all demo profile values; attempt only an ignored role field.
$body=@{revision=$me.revision;name=$me.displayName;phone=$me.phone;email=$me.email;birthYear=$me.birthYear;role='customer'}
$result=Call PUT '/api/auth/profile' $body $token
if($result.Status-ne200){throw 'Admin self-profile route is inaccessible'}
Write-Output 'PASS admin self-profile uses SQL API'
if($result.Data.role-ne'admin'){throw 'Profile must not change account role'}
Write-Output 'PASS client profile cannot override SQL admin role'
$body.revision='invalid-revision'
if((Call PUT '/api/auth/profile' $body $token).Status-ne409){throw 'Profile revision must be checked'}
Write-Output 'PASS admin profile checks revision'
Write-Output 'Completed 3 admin self-profile SQL/API checks; profile values preserved.'
