param(
 [Parameter(Mandatory=$true)][ValidatePattern('^[a-z][a-z0-9-]{4,62}$')][string]$ProjectId,
 [Parameter(Mandatory=$true)][string]$ServiceAccountPath,
 [Parameter(Mandatory=$true)][string]$AndroidConfigPath,
 [string]$FlutterRoot='D:\PTUDDD\test_do_an'
)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$private=Get-Content -LiteralPath $ServiceAccountPath -Raw|ConvertFrom-Json
if($private.type-ne'service_account'-or$private.project_id-ne$ProjectId-or!$private.private_key){throw 'Service account must belong to the selected Firebase project.'}
$android=Get-Content -LiteralPath $AndroidConfigPath -Raw|ConvertFrom-Json
if($android.project_info.project_id-ne$ProjectId){throw 'Android config and service account must use the same Firebase project.'}
$matches=@($android.client|Where-Object {$_.client_info.android_client_info.package_name-eq'com.example.test_do_an'})
if($matches.Count-ne1){throw 'Firebase Android package must be com.example.test_do_an.'}
$configPath=Join-Path $root 'appsettings.json'
$config=Get-Content -LiteralPath $configPath -Raw|ConvertFrom-Json
$dataDir=New-Item -ItemType Directory -Path (Join-Path $root 'App_Data') -Force
$credential=Join-Path $dataDir.FullName 'firebase-service-account.json'
if([IO.Path]::GetFullPath($ServiceAccountPath)-ne[IO.Path]::GetFullPath($credential)){Copy-Item -LiteralPath $ServiceAccountPath -Destination $credential}
$destination=Join-Path $FlutterRoot 'android\app\google-services.json'
if(!(Test-Path -LiteralPath (Split-Path -Parent $destination))){throw 'Flutter Android application directory was not found.'}
if([IO.Path]::GetFullPath($AndroidConfigPath)-ne[IO.Path]::GetFullPath($destination)){Copy-Item -LiteralPath $AndroidConfigPath -Destination $destination}
$push=[pscustomobject]@{Enabled=$true;ProjectId=$ProjectId;CredentialsPath=$credential}
$config|Add-Member -NotePropertyName Push -NotePropertyValue $push -Force
$config|ConvertTo-Json -Depth 30|Set-Content -LiteralPath $configPath -Encoding utf8
Write-Output 'Local Firebase configuration saved. No credentials printed or uploaded.'
Write-Output 'Restart the API and rebuild Flutter. In the app, open Notifications > Settings > Push notifications.'
