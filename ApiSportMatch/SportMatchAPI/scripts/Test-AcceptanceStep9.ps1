param([string]$BaseUrl='http://127.0.0.1:5006')
$ErrorActionPreference='Stop'
$apiRoot=Split-Path $PSScriptRoot -Parent
New-Item -ItemType Directory -Force (Join-Path $apiRoot '.tmp') | Out-Null
$cases=@(
 @{name='staff';script='Test-StaffApi.ps1';args=@('-AttendanceFixture')},
 @{name='venue-review';script='Test-ReviewApi.ps1';args=@()},
 @{name='social';script='Test-SocialApi.ps1';args=@('-TimeFixture')},
 @{name='tournament';script='Test-TournamentRegression.ps1';args=@('-TimeFixture')},
 @{name='communication';script='Test-CommunicationIsolation.ps1';args=@()},
 @{name='reports-realtime';script='Test-ReportsRealtime.ps1';args=@()},
 @{name='account';script='Test-AccountApi.ps1';args=@('-SqlFixture')},
 @{name='sessions';script='Test-SessionLifecycle.ps1';args=@()},
 @{name='firebase-legacy';script='Test-FirebaseAuth.ps1';args=@()}
)
$results=@()
foreach($case in $cases){
 $path=Join-Path $apiRoot ('scripts/'+$case.script)
 $log=Join-Path $apiRoot ('.tmp/acceptance9-'+$case.name+'.log')
 $started=Get-Date
 & pwsh -NoProfile -File $path -BaseUrl $BaseUrl @($case.args) *> $log
 $exit=$LASTEXITCODE
 $text=[IO.File]::ReadAllText($log)
 $passed=([regex]::Matches($text,'(?m)^PASS')).Count
 $results+=@{suite=$case.name;exit=$exit;passed=$passed;seconds=[int]((Get-Date)-$started).TotalSeconds;log=$log}
 $results|ConvertTo-Json -Depth 4|Set-Content (Join-Path $apiRoot '.tmp/acceptance9-http-results.json') -Encoding utf8
 Write-Output ($case.name+': exit='+$exit+'; PASS='+$passed)
 if($exit-ne0){Get-Content $log -Tail 7}
}

if(@($results | Where-Object {$_.exit -ne 0}).Count -gt 0){exit 1}
