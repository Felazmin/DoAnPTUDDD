$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $root
$config = Get-Content -LiteralPath (Join-Path $root 'appsettings.json') -Raw | ConvertFrom-Json
$connection = $config.ConnectionStrings.SportMatchDb
if ([string]::IsNullOrWhiteSpace($connection)) {
    throw 'Missing ConnectionStrings:SportMatchDb in saved appsettings.json. Do not send the password in chat.'
}
if ($connection -match 'YOUR_SQL_|DIEN_|TEN_DANG_NHAP_SQL|MAT_KHAU_SQL') {
    throw 'Replace connection placeholders locally before initializing the database.'
}
$env:TEMP = (New-Item -ItemType Directory -Path (Join-Path $root '.tmp') -Force).FullName
$env:TMP = $env:TEMP
$env:NUGET_PACKAGES = (New-Item -ItemType Directory -Path (Join-Path $env:TEMP 'nuget-packages') -Force).FullName
$env:NUGET_HTTP_CACHE_PATH = (New-Item -ItemType Directory -Path (Join-Path $env:TEMP 'nuget-http') -Force).FullName
$env:DOTNET_CLI_TELEMETRY_OPTOUT = '1'
$env:ASPNETCORE_ENVIRONMENT = 'Development'
$dotnet = Join-Path $env:ProgramFiles 'dotnet/dotnet.exe'
& $dotnet tool restore
if ($LASTEXITCODE -ne 0) { throw 'EF tool restore failed.' }
& $dotnet ef database update
if ($LASTEXITCODE -ne 0) { throw 'Database update failed. Check SQL login and database creation permissions locally.' }
& $dotnet run --no-launch-profile -- --seed-demo=true
if ($LASTEXITCODE -ne 0) { throw 'Demo seed failed.' }
Write-Output 'Database migrated and demo identities seeded. Existing passwords were not reset.'
