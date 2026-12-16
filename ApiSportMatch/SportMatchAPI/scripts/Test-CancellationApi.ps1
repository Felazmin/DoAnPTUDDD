param([string]$BaseUrl='http://localhost:5006')
. (Join-Path $PSScriptRoot 'Approve-TestVenue.ps1')
$ErrorActionPreference='Stop';$script:checks=0
function Call([string]$Method,[string]$Path,$Body=$null,[string]$Token='') {
  $p=@{Method=$Method;Uri="$BaseUrl$Path";SkipHttpErrorCheck=$true;TimeoutSec=30}
  if($Token){$p.Headers=@{Authorization="Bearer $Token"}}
  if($null-ne$Body){$p.Body=ConvertTo-Json -InputObject $Body -Depth 15 -Compress;$p.ContentType='application/json; charset=utf-8'}
  for($attempt=0;$attempt-lt4;$attempt++){$r=Invoke-WebRequest @p;if([int]$r.StatusCode-ne429){break};Write-Output 'Waiting for fixture rate window...'|Out-Host;Start-Sleep -Seconds 22};$d=$null;if($r.Content){try{$d=ConvertFrom-Json -InputObject $r.Content}catch{}}
  @{Status=[int]$r.StatusCode;Data=$d}
}
function Check($Ok,[string]$Label){if(!$Ok){throw "FAIL $Label"};$script:checks++;Write-Output "PASS $Label"}
function Login($Id){$r=Call POST '/api/auth/login' @{identifier=$Id;password='Demo1234'};if($r.Status-ne200){throw 'Login failed'};$r.Data.accessToken}
$owner=Login 'owner@nvh.demo';$other=Login 'other-owner@nvh.demo';$customer=Login 'demo@nvh.vn';$customer2=Login 'minhphat@nvh.demo'
$create=@{requestId=[guid]::NewGuid().ToString();name="Kiểm thử hủy API $([guid]::NewGuid().ToString().Substring(0,8))";address='73/1 Nguyễn Đỗ Cung, Tây Thạnh, TP.HCM';sport='Cầu lông';phone='0901234567';openHour=0;closeHour=24;active=$true}
$v=(Call POST '/api/owner/venues' $create $owner).Data;$id=$v.id
function Venue {((Call GET '/api/owner/venues' $null $owner).Data|Where-Object id -eq $id)}
function Book([int]$Days,[int]$Hour,[bool]$Paid=$false){
  $body=@{requestId=[guid]::NewGuid().ToString();courtId=$script:cid;date=[DateTime]::UtcNow.AddHours(7).Date.AddDays($Days).ToString('yyyy-MM-dd');startHour=$Hour;hours=1;contactName='Kiểm thử hủy lịch';contactPhone='0901234567';expectedHourlyPrice=120000}
  $r=Call POST '/api/bookings' $body $customer;if($r.Status-ne201){throw 'Booking fixture failed'}
  if($Paid){$r=Call POST "/api/bookings/$($r.Data.id)/onsite-payment" @{revision=$r.Data.revision} $owner;if($r.Status-ne200){throw 'Receipt fixture failed'}};$r.Data
}
function Policy($Threshold,$Minimum,$Early,$Late){$current=Venue;$r=Call PUT "/api/owner/venues/$id/cancellation-policy" @{revision=$current.revision;thresholdHours=$Threshold;minimumHours=$Minimum;earlyPercent=$Early;latePercent=$Late} $owner;if($r.Status-ne200){throw 'Policy fixture failed'};$r.Data}
function Request($b){$body=@{requestId=[guid]::NewGuid().ToString();revision=$b.revision;reason='Không thể tham gia đúng lịch'};$r=Call POST "/api/bookings/$($b.id)/cancellation" $body $customer;if($r.Status-ne200){throw 'Cancellation fixture failed'};$r.Data}
function Approve($b){$body=@{requestId=[guid]::NewGuid().ToString();revision=$b.revision;approve=$true;note='Đồng ý hủy theo chính sách'};$r=Call POST "/api/bookings/$($b.id)/cancellation/review" $body $owner;if($r.Status-ne200){throw 'Review fixture failed'};$r.Data}
try{
  $v=(Call POST "/api/owner/venues/$id/courts" @{name='Sân 1';pricePerHour=120000;active=$true} $owner).Data;$script:cid=$v.courts[0].id
  Approve-TestVenue $BaseUrl $owner $id
  $v=Venue
  $b=Book 10 10 $true
  $newPolicy=@{revision=$v.revision;thresholdHours=168;minimumHours=0;earlyPercent=80;latePercent=30}
  Check ((Call PUT "/api/owner/venues/$id/cancellation-policy" $newPolicy $customer).Status-eq403) 'customer cannot edit policy'
  Check ((Call PUT "/api/owner/venues/$id/cancellation-policy" $newPolicy $other).Status-eq404) 'other owner cannot edit policy'
  $changed=Call PUT "/api/owner/venues/$id/cancellation-policy" $newPolicy $owner
  Check ($changed.Status-eq200) 'owner updates policy for new orders'
  Check ((Call PUT "/api/owner/venues/$id/cancellation-policy" $newPolicy $owner).Status-eq409) 'stale policy version rejected'
  $invalid=@{}+$newPolicy;$invalid.revision=$changed.Data.revision;$invalid.minimumHours=169
  Check ((Call PUT "/api/owner/venues/$id/cancellation-policy" $invalid $owner).Status-eq400) 'invalid cancellation deadline rejected'
  $b=(Call GET "/api/bookings/$($b.id)" $null $customer).Data
  Check ($b.cancellationPolicy.earlyPercent-eq95) 'existing order keeps policy snapshot'
  Check ($b.estimatedRefundAmount-eq114000) 'server supplies authoritative refund preview'
  $req=@{requestId=[guid]::NewGuid().ToString();revision=$b.revision;reason='Không thể tham gia đúng lịch'}
  Check ((Call POST "/api/bookings/$($b.id)/cancellation" $req).Status-eq401) 'anonymous cannot cancel'
  Check ((Call POST "/api/bookings/$($b.id)/cancellation" $req $owner).Status-eq403) 'owner cannot impersonate customer request'
  Check ((Call POST "/api/bookings/$($b.id)/cancellation" $req $customer2).Status-eq404) 'other customer cannot cancel order'
  $short=@{}+$req;$short.reason='abc';Check ((Call POST "/api/bookings/$($b.id)/cancellation" $short $customer).Status-eq400) 'short reason rejected'
  $wrongAmount=@{}+$req;$wrongAmount.expectedRefundAmount=0;Check ((Call POST "/api/bookings/$($b.id)/cancellation" $wrongAmount $customer).Status-eq409) 'changed refund quote requires reconfirmation'
  $r=Call POST "/api/bookings/$($b.id)/cancellation" $req $customer
  Check ($r.Status-eq200 -and $r.Data.refundAmount-eq114000 -and $r.Data.cancellationStatus-eq'requested') 'paid early cancellation locks 95 percent refund'
  Check ((Call POST "/api/bookings/$($b.id)/cancellation" $req $customer).Status-eq200) 'customer request retry idempotent'
  $available=(Call GET "/api/venues/$id/availability?date=$($b.date)").Data
  Check (!(($available.courts[0].slots|Where-Object hour -eq 10).available)) 'pending request keeps court occupied'
  $review=@{requestId=[guid]::NewGuid().ToString();revision=$r.Data.revision;approve=$true;note='Đồng ý hủy theo chính sách'}
  Check ((Call POST "/api/bookings/$($b.id)/cancellation/review" $review $customer).Status-eq403) 'customer cannot approve cancellation'
  Check ((Call POST "/api/bookings/$($b.id)/cancellation/review" $review $other).Status-eq404) 'wrong owner cannot approve'
  $stale=@{}+$review;$stale.revision=$b.revision;Check ((Call POST "/api/bookings/$($b.id)/cancellation/review" $stale $owner).Status-eq409) 'stale review rejected'
  $approved=Call POST "/api/bookings/$($b.id)/cancellation/review" $review $owner
  Check ($approved.Status-eq200 -and $approved.Data.status-eq'cancelled' -and $approved.Data.refundStatus-eq'pending') 'approval cancels order without pretending money refunded'
  Check ((Call POST "/api/bookings/$($b.id)/cancellation/review" $review $owner).Status-eq200) 'approval retry idempotent'
  $rebook=Call POST '/api/bookings' @{requestId=[guid]::NewGuid().ToString();courtId=$script:cid;date=$b.date;startHour=10;hours=1;contactName='Khách đặt lại sau hủy';contactPhone='0901234567';expectedHourlyPrice=120000} $customer2
  Check ($rebook.Status-eq201) 'approved cancellation releases slots transactionally'
  $refund=@{requestId=[guid]::NewGuid().ToString();revision=$approved.Data.revision;method='transfer';reference='Chuyển khoản thủ công thử nghiệm'}
  Check ((Call POST "/api/bookings/$($b.id)/refund" $refund $customer).Status-eq403) 'customer cannot mark refund completed'
  Check ((Call POST "/api/bookings/$($b.id)/refund" $refund $other).Status-eq404) 'wrong owner cannot record refund'
  $second=@{}+$refund;$second.requestId=[guid]::NewGuid().ToString()
  $send={param($Url,$Token,$Body,$RequestId) $r=Invoke-WebRequest -Uri $Url -Method POST -Headers @{Authorization="Bearer $Token"} -Body $Body -ContentType 'application/json; charset=utf-8' -SkipHttpErrorCheck -TimeoutSec 30;@{Code=[int]$r.StatusCode;Id=$RequestId}}
  $jobs=@(Start-ThreadJob -ScriptBlock $send -ArgumentList "$BaseUrl/api/bookings/$($b.id)/refund",$owner,($refund|ConvertTo-Json -Compress),$refund.requestId;Start-ThreadJob -ScriptBlock $send -ArgumentList "$BaseUrl/api/bookings/$($b.id)/refund",$owner,($second|ConvertTo-Json -Compress),$second.requestId)
  $results=@($jobs|Wait-Job|Receive-Job);$jobs|Remove-Job
  Check (@($results|Where-Object Code -eq 200).Count-eq1 -and @($results|Where-Object Code -eq 409).Count-eq1) 'concurrent refunds recorded once'
  $winner=($results|Where-Object Code -eq 200).Id;if($winner-ne$refund.requestId){$refund=$second}
  Check ((Call POST "/api/bookings/$($b.id)/refund" $refund $owner).Status-eq200) 'refund retry idempotent'
  $completed=(Call GET "/api/bookings/$($b.id)" $null $customer).Data
  Check ($completed.refundStatus-eq'completed' -and $completed.refundAmount-eq114000 -and $completed.paid) 'customer sees exact recorded refund'
  Check ((Call POST "/api/bookings/$($b.id)/onsite-payment" @{revision=$completed.revision} $owner).Status-eq409) 'cancelled order cannot be collected again'
  $late=Book 3 11 $true;$late=Request $late;Check ($late.refundAmount-eq36000) 'late request uses snapshotted late percentage'
  $unpaid=Book 3 12;$ur=Request $unpaid
  Check ($ur.refundAmount-eq0) 'unpaid cancellation never creates money to refund'
  Check ((Call POST "/api/bookings/$($unpaid.id)/onsite-payment" @{revision=$ur.revision} $owner).Status-eq409) 'cannot collect while cancellation is pending'
  $rejected=Call POST "/api/bookings/$($unpaid.id)/cancellation/review" @{requestId=[guid]::NewGuid().ToString();revision=$ur.revision;approve=$false;note='Khách cần xác nhận lại thời gian'} $owner
  Check ($rejected.Status-eq200 -and $rejected.Data.cancellationStatus-eq'rejected' -and $rejected.Data.canRequestCancellation) 'rejection keeps order and allows valid new request'
  $again=Request $rejected.Data;$again=Approve $again
  Check ($again.refundStatus-eq'none' -and $again.status-eq'cancelled') 'unpaid approved cancellation has no refund task'
  Check ((Call POST "/api/bookings/$($again.id)/refund" @{requestId=[guid]::NewGuid().ToString();revision=$again.revision;method='cash';reference='Không có tiền đã thu'} $owner).Status-eq409) 'cannot refund money never collected'
  $null=Policy 2 0 0 0;$zero=Book 3 13 $true
  Check ($zero.cancellationPolicy.earlyPercent-eq0 -and $zero.cancellationPolicy.latePercent-eq0) 'zero percent policy is not replaced by database default'
  $zero=Request $zero;Check ($zero.refundAmount-eq0) 'zero percent policy yields zero refund'
  $null=Policy 168 168 95 50;$deadline=Book 1 14
  Check (!$deadline.canRequestCancellation) 'minimum deadline disables request before cutoff'
  Check ((Call POST "/api/bookings/$($deadline.id)/cancellation" @{requestId=[guid]::NewGuid().ToString();revision=$deadline.revision;reason='Yêu cầu sau hạn tối thiểu'} $customer).Status-eq409) 'server enforces minimum deadline'
  $quote=@{thresholdHours=2;minimumHours=0;earlyPercent=95;latePercent=50}
  Check ((Call POST '/api/bookings' @{requestId=[guid]::NewGuid().ToString();courtId=$script:cid;date=$deadline.date;startHour=15;hours=1;contactName='Kiểm thử đổi chính sách';contactPhone='0901234567';expectedHourlyPrice=120000;expectedCancellationPolicy=$quote} $customer).Status-eq409) 'checkout must reconfirm changed cancellation policy'
}finally{if($id){$current=Venue;$cleanup=@{}+$create;$cleanup.active=$false;$cleanup.revision=$current.revision;$null=Call PUT "/api/owner/venues/$id" $cleanup $owner}}
Write-Output "Completed $script:checks cancellation/refund SQL checks; test venue retained inactive."
