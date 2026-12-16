param([string]$BaseUrl='http://localhost:5006')
$ErrorActionPreference='Stop'
function Call($method,$path,$body=$null,$token=''){$p=@{Method=$method;Uri="$BaseUrl$path";SkipHttpErrorCheck=$true;TimeoutSec=40};if($token){$p.Headers=@{Authorization="Bearer $token"}};if($null-ne$body){$p.Body=$body|ConvertTo-Json -Depth 10 -Compress;$p.ContentType='application/json; charset=utf-8'};for($i=0;$i-lt4;$i++){$r=Invoke-WebRequest @p;if([int]$r.StatusCode-ne429){break};Write-Output 'Waiting for demo login window...'|Out-Host;Start-Sleep -Seconds 22};if([int]$r.StatusCode-notin200,201){throw "Demo setup HTTP $($r.StatusCode)"};$r.Content|ConvertFrom-Json}
$token=(Call POST '/api/auth/login' @{identifier='owner@nvh.demo';password='Demo1234'}).accessToken
$v=(Call GET '/api/owner/venues' $null $token)|Where-Object id -eq 'cong-thuong-api'
if(!$v-or!$v.hasPublished-or!$v.active-or$v.adminSuspended){Write-Output 'Primary venue is not open and published; demo seed skipped.';return}
$today=[DateTimeOffset]::UtcNow.ToOffset([TimeSpan]::FromHours(7)).Date
$specs=@(@{id='8b786131-3d5f-4bd6-8c28-40d04e575101';title='Social Cầu Lông · Ghép đôi vui';day=1;hour=9;price=89000},@{id='8b786131-3d5f-4bd6-8c28-40d04e575102';title='Friday Smash · Giao lưu buổi tối';day=2;hour=18;price=69000})
foreach($spec in $specs){
 $probe=Invoke-WebRequest -Uri "$BaseUrl/api/social/events/$($spec.id)" -Headers @{Authorization="Bearer $token"} -SkipHttpErrorCheck
 if([int]$probe.StatusCode-eq200){Write-Output "Demo event exists: $($spec.title)";continue}
 $date=$today.AddDays($spec.day).ToString('yyyy-MM-dd');$available=Call GET "/api/venues/$($v.id)/availability?date=$date" $null $token
 $court=$null
 foreach($candidate in $available.courts){$free=@($candidate.slots|Where-Object{$_.hour-ge$spec.hour-and$_.hour-lt($spec.hour+2)-and$_.available});if($candidate.active-and$free.Count-eq2){$court=$candidate;break}}
 if(!$court){Write-Output "No free demo court: $($spec.title); existing bookings preserved.";continue}
 $body=@{requestId=$spec.id;venueId=$v.id;title=$spec.title;description='Buổi giao lưu mô phỏng trong đồ án SportMatch: đăng ký cá nhân, ghép đôi và luân phiên chơi tại sân. Dùng dữ liệu và chứng từ thử nghiệm khi trình bày.';start="${date}T$($spec.hour.ToString('00')):00:00+07:00";minutes=90;capacity=12;price=$spec.price;active=$true;courtIds=@($court.id)}
 $null=Call POST '/api/social/events' $body $token;Write-Output "Created demo social: $($spec.title), $date, court $($court.name)"
}
