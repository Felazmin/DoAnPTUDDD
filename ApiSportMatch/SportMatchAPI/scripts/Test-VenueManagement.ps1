param([string]$BaseUrl='http://localhost:5006')
. (Join-Path $PSScriptRoot 'Approve-TestVenue.ps1')
$ErrorActionPreference='Stop'
$script:checks=0
function Call([string]$Method,[string]$Path,$Body=$null,[string]$Token='') {
  $p=@{Method=$Method;Uri="$BaseUrl$Path";SkipHttpErrorCheck=$true;TimeoutSec=30}
  if($Token){$p.Headers=@{Authorization="Bearer $Token"}}
  if($null-ne$Body){$p.Body=ConvertTo-Json -InputObject $Body -Depth 15 -Compress;$p.ContentType='application/json; charset=utf-8'}
  for($attempt=0;$attempt-lt4;$attempt++){$r=Invoke-WebRequest @p;if([int]$r.StatusCode-ne429){break};Write-Output 'Waiting for fixture rate window...'|Out-Host;Start-Sleep -Seconds 22}
  $d=$null;if($r.Content){try{$d=ConvertFrom-Json -InputObject $r.Content}catch{}}
  @{Status=[int]$r.StatusCode;Data=$d}
}
function Check($Condition,[string]$Label){if(!$Condition){throw "FAIL: $Label"};$script:checks++;Write-Output "PASS $Label"}
function Login([string]$Id){$r=Call POST '/api/auth/login' @{identifier=$Id;password='Demo1234'};if($r.Status-ne200){throw 'Demo login failed'}; $r.Data.accessToken}
$owner=Login 'owner@nvh.demo';$other=Login 'other-owner@nvh.demo';$customer=Login 'demo@nvh.vn'
$request=[guid]::NewGuid().ToString()
$inputVenue=@{name="Kiểm thử quản lý API $($request.Substring(0,8))";address='73/1 Nguyễn Đỗ Cung, Tây Thạnh, TP.HCM';sport='Cầu lông';phone='0901234567';openHour=6;closeHour=22;active=$true;requestId=$request}
$v=(Call POST '/api/owner/venues' $inputVenue $owner)
Check ($v.Status-eq201) 'owner creates venue'
$id=$v.Data.id
try {
  Check ((Call POST '/api/owner/venues' $inputVenue $owner).Status-eq200) 'venue retry is idempotent'
  Check ((Call GET '/api/owner/venues').Status-eq401) 'anonymous cannot manage'
  Check ((Call POST '/api/owner/venues' $inputVenue $customer).Status-eq403) 'customer cannot manage'
  $v=(Call POST "/api/owner/venues/$id/courts" @{name='Sân 1';pricePerHour=120000;active=$true} $owner).Data
  $court=$v.courts[0];$cid=$court.id
  Check ($cid-gt0) 'owner creates child court'
  Check ((Call POST "/api/owner/venues/$id/courts" @{name='Sân 2';pricePerHour=12345;active=$true} $owner).Status-eq400) 'reject invalid price increment'
  Check ((Call POST "/api/owner/venues/$id/courts" @{name='Sân khác';pricePerHour=120000;active=$true} $other).Status-eq404) 'other owner cannot write venue'
  $date=[DateTime]::UtcNow.AddHours(7).Date.AddDays(20).ToString('yyyy-MM-dd')
  $weekday=[int]([DateTime]::Parse($date).DayOfWeek);if($weekday-eq0){$weekday=7}
  $bands=@(@{weekday=$weekday;fromHour=10;toHour=11;fromDate=$date;toDate=$date;price=180000},@{weekday=$weekday;fromHour=11;toHour=12;fromDate=$date;toDate=$date;price=200000})
  $prices=Call PUT "/api/owner/venues/$id/courts/$cid/prices" @{revision=$court.revision;bands=$bands} $owner
  Check ($prices.Status-eq200) 'save dated hourly price bands'
  Check ((Call PUT "/api/owner/venues/$id/courts/$cid/prices" @{revision=$court.revision;bands=$bands} $owner).Status-eq409) 'reject stale price revision'
  $court=$prices.Data.courts[0]
  Check ((Call PUT "/api/owner/venues/$id/courts/$cid/prices" @{revision=$court.revision;bands=@($bands[0],$bands[0])} $owner).Status-eq400) 'reject overlapping bands'
  Approve-TestVenue $BaseUrl $owner $id
  $available=(Call GET "/api/venues/$id/availability?date=$date").Data
  Check (($available.courts[0].slots|Where-Object hour -eq 10).price-eq180000) 'customer reads server hourly price'
  $booking=@{requestId=[guid]::NewGuid().ToString();courtId=$cid;date=$date;startHour=10;hours=2;contactName='Kiểm thử bảng giá';contactPhone='0901234567';expectedHourlyPrice=120000}
  Check ((Call POST '/api/bookings' $booking $customer).Status-eq409) 'reject outdated quote'
  $booking.expectedHourlyPrice=180000;$booking.expectedHourlyRates=@(180000,200000)
  $order=Call POST '/api/bookings' $booking $customer
  Check ($order.Status-eq201 -and $order.Data.total-eq380000) 'sum different prices across hours'
  $orderId=$order.Data.id
  $bands[0].price=190000
  $updated=Call PUT "/api/owner/venues/$id/courts/$cid/prices" @{revision=$court.revision;bands=$bands} $owner
  Check ($updated.Status-eq200 -and (Call GET "/api/bookings/$orderId" $null $customer).Data.total-eq380000) 'price edit preserves existing order total'
  $block=@{courtId=$cid;date=$date;startHour=10;hours=1;reason='Bảo trì thử nghiệm';requestId=[guid]::NewGuid().ToString()}
  Check ((Call POST "/api/owner/venues/$id/blocks" $block $owner).Status-eq409) 'cannot block over customer booking'
  $block.startHour=12
  $blocked=Call POST "/api/owner/venues/$id/blocks" $block $owner
  Check ($blocked.Status-eq200) 'owner blocks free hour'
  Check ((Call POST "/api/owner/venues/$id/blocks" $block $owner).Status-eq200) 'block retry is idempotent'
  $available=(Call GET "/api/venues/$id/availability?date=$date").Data
  Check (!($available.courts[0].slots|Where-Object hour -eq 12).available) 'customer sees blocked hour'
  $b=$blocked.Data.blocks[0]
  Check ((Call DELETE "/api/owner/venues/$id/blocks/$($b.id)?revision=stale" $null $owner).Status-eq409) 'stale unblock rejected'
  $rev=[uri]::EscapeDataString($b.revision)
  Check ((Call DELETE "/api/owner/venues/$id/blocks/$($b.id)?revision=$rev" $null $other).Status-eq404) 'other owner cannot unblock'
  Check ((Call DELETE "/api/owner/venues/$id/blocks/$($b.id)?revision=$rev" $null $owner).Status-eq200) 'owner unblocks hour'
  $available=(Call GET "/api/venues/$id/availability?date=$date").Data
  Check (($available.courts[0].slots|Where-Object hour -eq 12).available) 'unblocked hour available again'
  $v=(Call GET '/api/owner/venues' $null $owner).Data|Where-Object id -eq $id
  $court=$v.courts[0]
  $closed=Call PUT "/api/owner/venues/$id/courts/$cid" @{name=$court.name;pricePerHour=120000;active=$false;revision=$court.revision} $owner
  Check ($closed.Status-eq200 -and !((Call GET "/api/venues/$id/availability?date=$date").Data.courts[0].slots|Where-Object hour -eq 14).available) 'closing child court prevents new booking'
  $court=$closed.Data.courts[0]
  $null=Call PUT "/api/owner/venues/$id/courts/$cid" @{name=$court.name;pricePerHour=120000;active=$true;revision=$court.revision} $owner
  $raceBook=@{requestId=[guid]::NewGuid().ToString();courtId=$cid;date=$date;startHour=18;hours=1;contactName='Kiểm thử đồng thời';contactPhone='0901234567';expectedHourlyPrice=120000}|ConvertTo-Json -Compress
  $raceBlock=@{courtId=$cid;date=$date;startHour=18;hours=1;reason='Khóa đồng thời';requestId=[guid]::NewGuid().ToString()}|ConvertTo-Json -Compress
  $send={param($Url,$Token,$Body) $r=Invoke-WebRequest -Uri $Url -Method POST -Headers @{Authorization="Bearer $Token"} -Body $Body -ContentType 'application/json; charset=utf-8' -SkipHttpErrorCheck -TimeoutSec 30;[int]$r.StatusCode}
  $jobs=@(Start-ThreadJob -ScriptBlock $send -ArgumentList "$BaseUrl/api/bookings",$customer,$raceBook;Start-ThreadJob -ScriptBlock $send -ArgumentList "$BaseUrl/api/owner/venues/$id/blocks",$owner,$raceBlock)
  $results=@($jobs|Wait-Job|Receive-Job);$jobs|Remove-Job
  Check (($results|Where-Object{$_-in200,201}).Count-eq1 -and ($results|Where-Object{$_-eq409}).Count-eq1) 'booking versus block race has exactly one winner'
  $v=(Call GET '/api/owner/venues' $null $owner).Data|Where-Object id -eq $id
  $edit=@{}+$inputVenue;$edit.revision=$v.revision;$edit.closeHour=10
  Check ((Call PUT "/api/owner/venues/$id" $edit $owner).Status-eq409) 'cannot shorten hours across existing bookings'
} finally {
  if($id){
    $v=(Call GET '/api/owner/venues' $null $owner).Data|Where-Object id -eq $id
    if($v){$cleanup=@{}+$inputVenue;$cleanup.active=$false;$cleanup.revision=$v.revision;$null=Call PUT "/api/owner/venues/$id" $cleanup $owner}
  }
}
Write-Output "Completed $script:checks SQL/API checks. Test venue retained inactive to preserve its test order."
