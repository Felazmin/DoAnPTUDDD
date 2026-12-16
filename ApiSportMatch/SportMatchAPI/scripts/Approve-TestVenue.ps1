# Shared fixture setup: test venues must pass the same public review workflow as real venues.
function Approve-TestVenue([string]$BaseUrl,[string]$OwnerToken,[string]$VenueId) {
 function FixtureCall($method,$path,$body=$null,$token='') {
  $p=@{Method=$method;Uri="$BaseUrl$path";SkipHttpErrorCheck=$true;TimeoutSec=30};if($token){$p.Headers=@{Authorization="Bearer $token"}};if($null-ne$body){$p.Body=$body|ConvertTo-Json -Depth 10 -Compress;$p.ContentType='application/json; charset=utf-8'}
  for($i=0;$i-lt4;$i++){$r=Invoke-WebRequest @p;if([int]$r.StatusCode-ne429){break};Write-Output 'Waiting for fixture authentication window...'|Out-Host;Start-Sleep -Seconds 22}
  if([int]$r.StatusCode-notin200,201){throw "Review fixture failed: $method $path HTTP $($r.StatusCode)"};$r.Content|ConvertFrom-Json
 }
 $venues=FixtureCall GET '/api/owner/venues' $null $OwnerToken;$v=$venues|Where-Object id -eq $VenueId
 if(!$v){throw 'Review fixture venue missing'}
 if(!$v.courts.Count){$null=FixtureCall POST "/api/owner/venues/$VenueId/courts" @{name='Sân kiểm thử hồ sơ';pricePerHour=120000;active=$true} $OwnerToken}
 foreach($kind in @('photo','document')) {
  $g=FixtureCall GET "/api/owner/venues/$VenueId/media" $null $OwnerToken
  if(($kind-eq'photo'-and$g.photos.Count)-or($kind-eq'document'-and$g.documents.Count)){continue}
  $p=@{Method='POST';Uri="$BaseUrl/api/owner/venues/$VenueId/media/$kind";Headers=@{Authorization="Bearer $OwnerToken"};Form=@{requestId=[guid]::NewGuid().ToString();revision=$g.targetRevision;file=(Get-Item -LiteralPath 'D:\PTUDDD\test_do_an\assets\figma\ae34c.png')};SkipHttpErrorCheck=$true;TimeoutSec=30}
  for($i=0;$i-lt4;$i++){$r=Invoke-WebRequest @p;if([int]$r.StatusCode-ne429){break};Write-Output 'Waiting for fixture upload window...'|Out-Host;Start-Sleep -Seconds 22}
  if([int]$r.StatusCode-ne200){throw "Review fixture upload failed: $kind"}
 }
 $v=(FixtureCall GET '/api/owner/venues' $null $OwnerToken)|Where-Object id -eq $VenueId
 $s=FixtureCall POST "/api/owner/venues/$VenueId/submission" @{requestId=[guid]::NewGuid().ToString();revision=$v.revision;representative='Chủ sân kiểm thử';note='Hồ sơ kiểm thử tự động, không dùng để xác minh pháp lý thật.';consent=$true} $OwnerToken
 $admin=(FixtureCall POST '/api/auth/login' @{identifier='admin@nvh.demo';password='Demo1234'}).accessToken
 $null=FixtureCall POST "/api/admin/submissions/$($s.id)/decision" @{requestId=[guid]::NewGuid().ToString();revision=$s.revision;venueRevision=$s.venueRevision;decision='approved';reason='Duyệt dữ liệu fixture kiểm thử tự động';password='Demo1234'} $admin
}
