# PowerShell 7. Isolated API fixtures; uses existing demo accounts and review workflow.
param([string]$BaseUrl=$(if($env:API_BASE_URL){$env:API_BASE_URL}else{'http://localhost:5006'}))
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'Approve-TestVenue.ps1')
function Call($method,$path,$body=$null,$token='') {
 $p=@{Method=$method;Uri="$BaseUrl$path";SkipHttpErrorCheck=$true;TimeoutSec=40}
 if($token){$p.Headers=@{Authorization="Bearer $token"}}
 if($null-ne$body){$p.Body=ConvertTo-Json -InputObject $body -Depth 12 -Compress;$p.ContentType='application/json; charset=utf-8'}
 for($i=0;$i-lt4;$i++){$r=Invoke-WebRequest @p;if([int]$r.StatusCode-ne429){break};Start-Sleep -Seconds 22}
 if([int]$r.StatusCode-notin200,201){throw "Tournament demo setup $method $path HTTP $($r.StatusCode); response withheld"}
 if($r.Content){ConvertFrom-Json -InputObject $r.Content}
}
function StableId($key){$bytes=[System.Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes("SportMatch:tournament-demo:$key"));([guid]::new([byte[]]$bytes[0..15])).ToString()}
function Login($identifier){(Call POST '/api/auth/login' @{identifier=$identifier;password='Demo1234'}).accessToken}
$owner=Login 'owner@nvh.demo'
$venueRequest='e769580e-99fd-46ef-9a31-6cde3ef93060';$vid='venue-'+([guid]$venueRequest).ToString('N')
$v=(Call GET '/api/owner/venues' $null $owner)|Where-Object id -eq $vid
if(!$v){$v=Call POST '/api/owner/venues' @{requestId=$venueRequest;name='SportMatch · Sân giải đấu minh họa';address='Cơ sở dữ liệu minh họa giải đấu riêng tại TP.HCM';sport='Cầu lông';phone='0901234567';openHour=6;closeHour=23;active=$true} $owner}
if(!$v.active-or$v.adminSuspended){throw 'Demo venue is closed; existing venue state preserved.'}
if(!$v.courts.Count){$v=Call POST "/api/owner/venues/$vid/courts" @{name='Sân thi đấu minh họa';pricePerHour=120000;active=$true} $owner}
if(!$v.hasPublished){Approve-TestVenue $BaseUrl $owner $vid;$v=(Call GET '/api/owner/venues' $null $owner)|Where-Object id -eq $vid}
$court=$v.courts|Where-Object active|Select-Object -First 1
if(!$court){throw 'Demo venue has no active court; existing courts preserved.'}
# Add the isolated demo venue to the existing demo employee without changing other scopes or password.
$demoStaff=(Call GET '/api/owner/employees' $null $owner)|Where-Object phone -eq '0909000001'|Select-Object -First 1
if($demoStaff-and$demoStaff.active-and$vid-notin@($demoStaff.venueIds)) {
 $staffBody=@{requestId=$demoStaff.id;name=$demoStaff.name;phone=$demoStaff.phone;position=$demoStaff.position;active=$demoStaff.active;permissions=@($demoStaff.permissions);venueIds=@($demoStaff.venueIds)+@($vid);revision=$demoStaff.revision}
 $null=Call PUT "/api/owner/employees/$($demoStaff.id)" $staffBody $owner
 Write-Output 'Added tournament demo venue to employee 0909000001; existing permissions and password preserved.'
}
$today=[DateTimeOffset]::UtcNow.ToOffset([TimeSpan]::FromHours(7)).Date
$events=@()
foreach($spec in @(@{day=1;hour=14;minutes=240;title='Giải đôi SportMatch · Lịch đấu mẫu'},@{day=3;hour=9;minutes=120;title='Giải đôi phong trào · Mở đăng ký'})) {
 $date=$today.AddDays($spec.day).ToString('yyyy-MM-dd');$eid=StableId "event:${date}:$($spec.hour)"
 $probe=Invoke-WebRequest -Uri "$BaseUrl/api/tournaments/events/$eid" -Headers @{Authorization="Bearer $owner"} -SkipHttpErrorCheck -TimeoutSec 30
 if([int]$probe.StatusCode-eq200){$e=$probe.Content|ConvertFrom-Json}
 elseif([int]$probe.StatusCode-eq404){
  $body=@{requestId=$eid;venueId=$vid;title=$spec.title;description='Giải đôi minh họa riêng: mỗi suất là một đội hai người, xác nhận chứng từ thủ công và xếp lịch trận 30 phút. Không thực hiện giao dịch ngân hàng thật.';start="${date}T$($spec.hour.ToString('00')):00:00+07:00";minutes=$spec.minutes;capacity=8;price=150000;active=$true;courtIds=@($court.id)}
  $e=Call POST '/api/tournaments/events' $body $owner
 } else {throw "Cannot inspect demo event HTTP $($probe.StatusCode)"}
 if($e.cancelledAt){Write-Output "Existing cancelled demo preserved: $eid";continue}
 $events+=,$e;Write-Output "Tournament $($e.id): $($e.title), $($e.start), venue=$vid"
}
if(!$events.Count){return}
$e=$events[0];$tickets=@();$fixtureImage=Join-Path $PSScriptRoot '..\..\..\test_do_an\assets\figma\ae34c.png'
if(!(Test-Path -LiteralPath $fixtureImage)){throw 'Demo fixture image missing; events created, no fake payment records written.'}
foreach($spec in @(@{login='demo@nvh.vn';team='Đội Smash Xanh';partner='Nguyễn Thảo Vy';name='Nguyễn Văn Hùng'},@{login='minhphat@nvh.demo';team='Đội Cầu Vàng';partner='Đặng Tấn Đạt';name='Lê Minh Phát'})) {
 $customer=Login $spec.login;$oid=StableId "order:$($e.id):$($spec.login)"
 $probe=Invoke-WebRequest -Uri "$BaseUrl/api/tournaments/orders/$oid" -Headers @{Authorization="Bearer $customer"} -SkipHttpErrorCheck -TimeoutSec 30
 if([int]$probe.StatusCode-eq200){$o=$probe.Content|ConvertFrom-Json}else{
  $o=Call POST '/api/tournaments/orders' @{requestId=$oid;eventId=$e.id;quantity=1;teamName=$spec.team;partnerName=$spec.partner;birthYear=1995;email=$spec.login;skillLevel='3.5';acceptedTerms=$true;contactName=$spec.name;contactPhone='0901234567';note='Đăng ký minh họa, không chuyển tiền thật';consent=$true;expectedTotal=$e.price} $customer
 }
 if($o.cancelled){Write-Output "Cancelled demo registration preserved: $oid";continue}
 if($o.paymentState-in@('awaiting_proof','rejected')) {
  $r=Invoke-WebRequest -Method POST -Uri "$BaseUrl/api/tournaments/orders/$oid/proof" -Headers @{Authorization="Bearer $customer"} -Form @{requestId=(StableId "proof:$oid");revision=$o.revision;file=(Get-Item -LiteralPath $fixtureImage)} -SkipHttpErrorCheck -TimeoutSec 30
  if([int]$r.StatusCode-ne200){throw "Demo proof upload HTTP $($r.StatusCode)"};$up=$r.Content|ConvertFrom-Json
  $o=Call POST "/api/tournaments/orders/$oid/submit-proof" @{requestId=(StableId "submit:$oid");revision=$up.order.revision;proofId=$up.proofId} $customer
 }
 if($o.paymentState-eq'pending'){$o=Call POST "/api/tournaments/orders/$oid/payment-review" @{requestId=(StableId "review:$oid");revision=$o.revision;approve=$true;note='Xác nhận chứng từ minh họa; không có chuyển tiền ngân hàng thật'} $owner}
 if($o.paymentState-eq'paid'){$tickets+=,$o}
}
if($tickets.Count-eq2){
 $mid=StableId "match:$($e.id)";$matches=Call GET "/api/tournaments/events/$($e.id)/matches" $null $owner
 if(!($matches.items|Where-Object id -eq $mid)){$null=Call POST "/api/tournaments/events/$($e.id)/matches" @{requestId=$mid;first=$tickets[0].id;second=$tickets[1].id;start=$e.start;courtId=$court.id} $owner}
 Write-Output "Scheduled future demo match $mid; results require real API check-in window and match end."
}
Write-Output "Demo ready at $BaseUrl; API_BASE_URL=$BaseUrl; isolated venue=$vid. Re-running preserves existing records."

