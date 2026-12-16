param([string]$BaseUrl='http://127.0.0.1:5092')
$ErrorActionPreference='Stop'
if($env:Testing__ExpectedDatabase -notmatch '^SportMatchPaymentChecks_[0-9a-f]{32}$'){throw 'Isolated database required.'}
$script:checks=0
function Check($ok,$name){if(!$ok){throw "FAIL $name"};$script:checks++;Write-Output "PASS $name"}
function Api($method,$path,$body=$null,$token=''){
 $p=@{Method=$method;Uri="$BaseUrl$path";SkipHttpErrorCheck=$true;TimeoutSec=30}
 if($token){$p.Headers=@{Authorization="Bearer $token"}}
 if($null-ne$body){$p.Body=ConvertTo-Json -InputObject $body -Depth 15 -Compress;$p.ContentType='application/json; charset=utf-8'}
 $r=Invoke-WebRequest @p;$data=$null;try{$data=$r.Content|ConvertFrom-Json}catch{}
 @{Status=[int]$r.StatusCode;Data=$data}
}
function Need($r){if($r.Status-notin@(200,201)){throw "Unexpected HTTP $($r.Status); body withheld"};$r.Data}
function Login($id){(Need (Api POST '/api/auth/login' @{identifier=$id;password='Demo1234'})).accessToken}
function Race($path,$left,$right,$token){
 $http=[Net.Http.HttpClient]::new();$messages=@()
 try{
  $tasks=@();foreach($body in @($left,$right)){
   $message=[Net.Http.HttpRequestMessage]::new([Net.Http.HttpMethod]::Post,"$BaseUrl$path");$messages+=$message
   $message.Headers.Authorization=[Net.Http.Headers.AuthenticationHeaderValue]::new('Bearer',$token)
   $message.Content=[Net.Http.StringContent]::new(($body|ConvertTo-Json -Depth 15 -Compress),[Text.Encoding]::UTF8,'application/json')
   $tasks+=$http.SendAsync($message)
  }
  foreach($task in $tasks){$response=$task.GetAwaiter().GetResult();try{[int]$response.StatusCode}finally{$response.Dispose()}}
 }finally{foreach($message in $messages){$message.Dispose()};$http.Dispose()}
}
$owner=Login 'owner@nvh.demo';$admin=Login 'admin@nvh.demo';$customer=Login 'demo@nvh.vn'
$typeBody=@{requestId=[guid]::NewGuid().ToString();name='Loại sân kiểm tra đồng thời bước 8';sport='Cầu lông';description='Dữ liệu trong database thử riêng';revision=''}
$statuses=@(Race '/api/engagement/court-types' $typeBody $typeBody $owner)
Check (@($statuses|Where-Object{$_-eq200}).Count-eq2) 'simultaneous identical draft submissions replay one result'
$types=Need (Api GET '/api/engagement/manage/court-types?search=đồng%20thời%20bước%208' $null $owner)
Check ($types.total-eq1) 'simultaneous request creates one court type only'
$type=$types.items[0]
$type=Need (Api POST "/api/engagement/court-types/$($type.id)/transition" @{requestId=[guid]::NewGuid().ToString();revision=$type.revision;state='pending';reason=''} $owner)
$approve=@{requestId=[guid]::NewGuid().ToString();revision=$type.revision;state='approved';reason='Đã kiểm tra đồng thời'}
$reject=@{requestId=[guid]::NewGuid().ToString();revision=$type.revision;state='rejected';reason='Cần kiểm tra bổ sung'}
$statuses=@(Race "/api/engagement/court-types/$($type.id)/transition" $approve $reject $admin)
Check (@($statuses|Where-Object{$_-eq200}).Count-eq1-and@($statuses|Where-Object{$_-eq409}).Count-eq1) 'concurrent incompatible admin decisions accept exactly one revision'
$today=[datetime]::UtcNow.AddHours(7).Date
$campaign=@{requestId=[guid]::NewGuid().ToString();code='STEP8NET';title='Kiểm tra hoàn tiền sau giảm';venueId='cong-thuong-api';sport='';kind='percent';value=10;maxDiscount=15000;minimum=120000;fromDate=$today.ToString('yyyy-MM-dd');toDate=$today.AddDays(30).ToString('yyyy-MM-dd');totalLimit=2;perCustomerLimit=1;active=$true;revision=''}
$v=Need (Api POST '/api/vouchers' $campaign $owner)
$date=$today.AddDays(25).ToString('yyyy-MM-dd')
$availability=Need (Api GET "/api/venues/cong-thuong-api/availability?date=$date" $null $customer);$court=$availability.courts[1].id
$q=Need (Api POST '/api/vouchers/quote' @{code='STEP8NET';courtId=$court;date=$date;startHour=10;hours=1} $customer)
$body=@{requestId=[guid]::NewGuid().ToString();courtId=$court;date=$date;startHour=10;hours=1;contactName='Khách kiểm tra bước 8';contactPhone='0901234567';expectedHourlyPrice=120000;expectedHourlyRates=@(120000);paymentMethod='onsite';voucherCode=$q.code;expectedDiscount=$q.discount;expectedVoucherRevision=$q.revision}
$statuses=@(Race '/api/bookings' $body $body $customer)
Check (@($statuses|Where-Object{$_-eq201}).Count-eq1-and@($statuses|Where-Object{$_-eq200}).Count-eq1) 'concurrent booking retries create once and replay once'
$booking=Need (Api POST '/api/bookings' $body $customer)
Check ($booking.total-eq108000-and$booking.discount-eq12000) 'booking replay preserves discounted net payable'
$paid=Need (Api POST "/api/bookings/$($booking.id)/onsite-payment" @{revision=$booking.revision} $owner)
$request=Need (Api POST "/api/bookings/$($booking.id)/cancellation" @{requestId=[guid]::NewGuid().ToString();revision=$paid.revision;reason='Cần hủy lịch thử riêng';expectedRefundAmount=102600} $customer)
$denied=Need (Api POST "/api/bookings/$($booking.id)/cancellation/review" @{requestId=[guid]::NewGuid().ToString();revision=$request.revision;approve=$false;note='Giữ lịch theo yêu cầu kiểm tra'} $owner)
Check ($denied.refundAmount-eq0-and$denied.cancellationStatus-eq'rejected') 'rejected cancellation clears refund quote'
$unavailable=Api POST '/api/vouchers/quote' @{code='STEP8NET';courtId=$court;date=$date;startHour=12;hours=1} $customer
Check ($unavailable.Status-eq400) 'rejected cancellation does not restore voucher quota'
$request=Need (Api POST "/api/bookings/$($booking.id)/cancellation" @{requestId=[guid]::NewGuid().ToString();revision=$denied.revision;reason='Gửi lại yêu cầu hủy thử';expectedRefundAmount=102600} $customer)
$decision=@{requestId=[guid]::NewGuid().ToString();revision=$request.revision;approve=$true;note='Đồng ý hủy lịch thử riêng'}
$cancelled=Need (Api POST "/api/bookings/$($booking.id)/cancellation/review" $decision $owner)
Check ($cancelled.refundAmount-eq102600) 'approved refund uses 95 percent of 108000 net payment'
Check ((Api POST "/api/bookings/$($booking.id)/cancellation/review" $decision $owner).Status-eq200) 'approved cancellation can replay without releasing twice'
Check ((Api POST '/api/vouchers/quote' @{code='STEP8NET';courtId=$court;date=$date;startHour=12;hours=1} $customer).Status-eq200) 'approved cancellation restores customer voucher allowance'
$left=@{requestId=[guid]::NewGuid().ToString();revision=$cancelled.revision;method='cash';reference='Đã hoàn tiền kiểm tra riêng'}
$right=@{}+$left;$right.requestId=[guid]::NewGuid().ToString()
$statuses=@(Race "/api/bookings/$($booking.id)/refund" $left $right $owner)
Check (@($statuses|Where-Object{$_-eq200}).Count-eq1-and@($statuses|Where-Object{$_-eq409}).Count-eq1) 'two concurrent refund records cannot double-record payment'
Write-Output "Completed $script:checks step 8 concurrency HTTP checks."
