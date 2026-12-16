param([string]$Database='')
$ErrorActionPreference='Stop'
$environmentNames=@('OutputPath','TEMP','TMP','ConnectionStrings__SportMatchDb','Testing__ExpectedDatabase','ASPNETCORE_ENVIRONMENT','ASPNETCORE_URLS','Development__AllowLabHttp','BookingPayments__ProofRoot')
$previousEnvironment=@{}
foreach($name in $environmentNames){$previousEnvironment[$name]=[Environment]::GetEnvironmentVariable($name,'Process')}

$project=Split-Path $PSScriptRoot -Parent
Set-Location -LiteralPath $project
$runRoot=Join-Path (Split-Path $project -Parent) 'artifacts\step8-concurrency'
$null=New-Item -ItemType Directory -Force -Path (Join-Path $runRoot 'tmp')
$env:OutputPath="$runRoot\";$env:TEMP=Join-Path $runRoot 'tmp';$env:TMP=$env:TEMP
if(!$Database){$Database='SportMatchPaymentChecks_'+[guid]::NewGuid().ToString('N')}
if($Database -notmatch '^SportMatchPaymentChecks_[0-9a-f]{32}$'){throw 'Refusing to run outside a dedicated payment-check database'}
$database=$Database
$testConnection="Server=lpc:(local);Initial Catalog=$database;Integrated Security=True;TrustServerCertificate=True"
$env:ConnectionStrings__SportMatchDb=$testConnection
$env:Testing__ExpectedDatabase=$database
$env:ASPNETCORE_ENVIRONMENT='Development';$env:ASPNETCORE_URLS='http://127.0.0.1:5092';$env:Development__AllowLabHttp='true'
$env:BookingPayments__ProofRoot=Join-Path $runRoot $database
$server=$null
try {
  dotnet build --no-restore -p:UseAppHost=false -v:q *> (Join-Path $runRoot 'isolated-build.log')
  if($LASTEXITCODE-ne0){throw 'Isolated build failed; see isolated-build.log'}
  dotnet ef database update --no-build --connection $testConnection *> (Join-Path $runRoot 'isolated-migrate.log')
  if($LASTEXITCODE-ne0){throw 'Isolated migration failed; log withheld to protect configuration'}
  dotnet (Join-Path $runRoot 'net10.0\SportMatchAPI.dll') --seed-demo=true "--ConnectionStrings:SportMatchDb=$testConnection" "--Testing:ExpectedDatabase=$database" *> (Join-Path $runRoot 'isolated-seed.log')
  if($LASTEXITCODE-ne0){throw 'Isolated seed failed'}
  if(Get-NetTCPConnection -LocalPort 5092 -State Listen -ErrorAction SilentlyContinue){throw 'Test port already in use'}
  $server=Start-Process dotnet -ArgumentList @((Join-Path $runRoot 'net10.0\SportMatchAPI.dll')) -WorkingDirectory $project -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $runRoot 'isolated-api.log') -RedirectStandardError (Join-Path $runRoot 'isolated-api-error.log')
  $ready=$false
  for($i=0;$i-lt30;$i++){if($server.HasExited){throw 'Isolated API failed to start; no HTTP checks will run'};try{$r=Invoke-WebRequest 'http://127.0.0.1:5092/health/database' -TimeoutSec 2;if($r.StatusCode-eq200){$ready=$true;break}}catch{};Start-Sleep -Seconds 1}
  if(!$ready){throw 'Isolated API not ready'}
  & (Join-Path $PSScriptRoot 'Invoke-Step8ConcurrencyChecks.ps1')
} finally {
  if($server-and!$server.HasExited){Stop-Process -Id $server.Id}
  foreach($name in $environmentNames){[Environment]::SetEnvironmentVariable($name,$previousEnvironment[$name],'Process')}
  Write-Output "Isolated API stopped. Test database retained for review: $database. No database deletion is performed."
}
