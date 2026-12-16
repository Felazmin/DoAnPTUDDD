param([string]$ApiRoot=(Split-Path $PSScriptRoot))
$ErrorActionPreference='Stop'
$env:ASPNETCORE_ENVIRONMENT='Development'
Push-Location $ApiRoot
try {
    dotnet run --no-build --no-launch-profile -- --seed-engagement=true
    if($LASTEXITCODE-ne0){throw 'Engagement demo seed failed.'}
} finally {Pop-Location}
