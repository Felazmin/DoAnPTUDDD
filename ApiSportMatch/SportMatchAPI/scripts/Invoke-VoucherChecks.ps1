param([string]$BaseUrl='http://127.0.0.1:5088')
$ErrorActionPreference='Stop'
if($env:Testing__ExpectedDatabase -notmatch '^SportMatchPaymentChecks_[0-9a-f]{32}$'){throw 'Isolated database guard required.'}
$script:checks=0
function Check($ok,$name){if(!$ok){throw "FAIL $name"};$script:checks++;Write-Output "PASS $name"}
function Api($method,$path,$body=$null,$token=''){
  $p=@{Method=$method;Uri="$BaseUrl$path";SkipHttpErrorCheck=$true;TimeoutSec=40}
  if($token){$p.Headers=@{Authorization="Bearer $token"}}
  if($null-ne$body){$p.Body=ConvertTo-Json -InputObject $body -Depth 20 -Compress;$p.ContentType='application/json; charset=utf-8'}
  $r=Invoke-WebRequest @p;$data=$null;try{$data=$r.Content|ConvertFrom-Json}catch{}
  @{Status=[int]$r.StatusCode;Data=$data}
}
function Need($r,$name){if($r.Status-notin@(200,201)){throw "$name HTTP $($r.Status) (response withheld)"};$r.Data}
function Login($id){(Need (Api POST '/api/auth/login' @{identifier=$id;password='Demo1234'}) 'login').accessToken}
$a=Login 'demo@nvh.vn';$b=Login 'minhphat@nvh.demo';$owner=Login 'owner@nvh.demo';$other=Login 'other-owner@nvh.demo';$admin=Login 'admin@nvh.demo';$viewer=Login '0909000002'
$today=[datetime]::UtcNow.AddHours(7).Date
$sql=@"
SET NOCOUNT ON;
IF DB_NAME()<>N'$($env:Testing__ExpectedDatabase)' OR DB_NAME() NOT LIKE 'SportMatchPaymentChecks[_]%' THROW 51200,'Wrong test database.',1;
INSERT INTO dbo.Venues(Id,Name,OwnerId,OpenHour,CloseHour,Address,Sport,Phone,Active,HasPublished,AdminSuspended,ReviewState,ReviewNote) SELECT 'voucher-second',N'Cơ sở thứ hai',Id,6,22,N'Địa điểm kiểm tra riêng',N'Cầu lông','0901234567',1,1,0,'approved','' FROM dbo.Users WHERE Identifier='owner@nvh.demo';
INSERT INTO dbo.Venues(Id,Name,OwnerId,OpenHour,CloseHour,Address,Sport,Phone,Active,HasPublished,AdminSuspended,ReviewState,ReviewNote) SELECT 'voucher-other',N'Cơ sở chủ sân khác',Id,6,22,N'Địa điểm kiểm tra riêng',N'Cầu lông','0901234567',1,1,0,'approved','' FROM dbo.Users WHERE Identifier='other-owner@nvh.demo';
INSERT INTO dbo.Courts(VenueId,Name,PricePerHour,Active) VALUES('voucher-second',N'Sân 1',120000,1),('voucher-other',N'Sân 1',120000,1);
"@
$sql | sqlcmd -S 'lpc:(local)' -E -C -b -d $env:Testing__ExpectedDatabase | Out-Null
if($LASTEXITCODE-ne0){throw 'Isolated venue fixture failed'}
$venues=Need (Api GET '/api/venues' $null $a) 'venues'
$court= (Need (Api GET "/api/venues/cong-thuong-api/availability?date=$($today.AddDays(4).ToString('yyyy-MM-dd'))" $null $a) 'courts').courts[2].id
$second=(Need (Api GET "/api/venues/voucher-second/availability?date=$($today.AddDays(4).ToString('yyyy-MM-dd'))" $null $a) 'second courts').courts[0].id
$foreign=(Need (Api GET "/api/venues/voucher-other/availability?date=$($today.AddDays(4).ToString('yyyy-MM-dd'))" $null $a) 'foreign courts').courts[0].id
function Campaign($code){@{requestId=[guid]::NewGuid().ToString();code=$code;title="Ưu đãi $code";venueId='cong-thuong-api';sport='';kind='percent';value=10;maxDiscount=15000;minimum=120000;fromDate=$today.AddDays(-1).ToString('yyyy-MM-dd');toDate=$today.AddDays(30).ToString('yyyy-MM-dd');totalLimit=5;perCustomerLimit=1;active=$true;revision=''}}
function Save($body,$token=$owner){Api POST '/api/vouchers' $body $token}
function Quote($code,$courtId=$court,$hours=1,$token=$a){Api POST '/api/vouchers/quote' @{code=$code;courtId=$courtId;date=$today.AddDays(4).ToString('yyyy-MM-dd');startHour=10;hours=$hours} $token}
function Managed($id,$token=$owner){@((Need (Api GET '/api/vouchers/manage' $null $token) 'manage').items|Where-Object id -eq $id)[0]}
$script:slot=0
function OrderInput($quote,$courtId=$court){
  $script:slot++;$index=$script:slot-1
  @{requestId=[guid]::NewGuid().ToString();courtId=$courtId;date=$today.AddDays(4+[math]::Floor($index/12)).ToString('yyyy-MM-dd');startHour=8+($index%12);hours=1;contactName='Khách ưu đãi';contactPhone='0901234567';expectedHourlyPrice=120000;paymentMethod='onsite';voucherCode=$quote.code;expectedDiscount=$quote.discount;expectedVoucherRevision=$quote.revision}
}
function CreateOrder($inputBody,$token=$a){Api POST '/api/bookings' $inputBody $token}
function ReadOrder($id,$token=$a){Need (Api GET "/api/bookings/$id" $null $token) 'read order'}
function ParallelOrders($left,$right,$leftToken,$rightToken){
  $http=[Net.Http.HttpClient]::new()
  try{
    $tasks=@();foreach($x in @(@{body=$left;token=$leftToken},@{body=$right;token=$rightToken})){
      $request=[Net.Http.HttpRequestMessage]::new([Net.Http.HttpMethod]::Post,"$BaseUrl/api/bookings")
      $request.Headers.Authorization=[Net.Http.Headers.AuthenticationHeaderValue]::new('Bearer',$x.token)
      $request.Content=[Net.Http.StringContent]::new(($x.body|ConvertTo-Json -Depth 10 -Compress),[Text.Encoding]::UTF8,'application/json')
      $tasks+=$http.SendAsync($request)
    }
    foreach($task in $tasks){$response=$task.GetAwaiter().GetResult();[int]$response.StatusCode}
  }finally{$http.Dispose()}
}

$body=Campaign 'COURT10'
Check ((Save $body $a).Status-eq403) 'customer cannot create campaigns'
Check ((Save $body $viewer).Status-eq403) 'employee cannot create campaigns'
$v=Need (Save $body) 'create owner coupon';Check ($v.code-eq'COURT10'-and$v.used-eq0) 'owner creates scoped campaign'
Check ((Save $body).Status-eq200) 'campaign creation retry is idempotent'
$copy=@{}+$body;$copy.requestId=[guid]::NewGuid().ToString();$copy.code='court10';$copy.venueId='voucher-other';Check ((Save $copy $other).Status-eq409) 'duplicate code rejected across issuers case-insensitively'
Check (@((Need (Api GET '/api/vouchers/manage' $null $other) 'other list').items|Where-Object id -eq $v.id).Count-eq0) 'owner cannot list another owners campaigns'
$copy=@{}+$body;$copy.requestId=[guid]::NewGuid().ToString();$copy.revision=$v.revision;$copy.venueId='voucher-other'
Check ((Api PUT "/api/vouchers/$($v.id)" $copy $other).Status-eq404) 'owner cannot edit another owners campaign'
Check (@((Need (Api GET '/api/vouchers/manage' $null $admin) 'admin list').items|Where-Object id -eq $v.id).Count-eq1) 'admin can manage system campaigns'
Check ((Api GET '/api/vouchers/manage' $null $a).Status-eq403) 'customer cannot use manager listing'
$bad=Campaign 'BADVALUE';$bad.value=100;Check ((Save $bad).Status-eq400) 'percent over 90 rejected'
$bad=Campaign 'BADFIXED';$bad.kind='amount';$bad.value=150000;$bad.minimum=120000;Check ((Save $bad).Status-eq400) 'fixed reduction cannot create zero or negative payable'
$bad=Campaign 'BADDATE';$bad.fromDate=$today.AddDays(2).ToString('yyyy-MM-dd');$bad.toDate=$today.ToString('yyyy-MM-dd');Check ((Save $bad).Status-eq400) 'reversed validity dates rejected'
$bad=Campaign 'BADLIMIT';$bad.totalLimit=1;$bad.perCustomerLimit=2;Check ((Save $bad).Status-eq400) 'per-customer limit cannot exceed global limit'
$bad=Campaign 'BADSCOPE';$bad.venueId='voucher-other';Check ((Save $bad).Status-eq400) 'owner cannot create coupon for foreign venue'
$q=Need (Quote 'court10') 'normalized quote';Check ($q.code-eq'COURT10'-and$q.discount-eq12000-and$q.total-eq108000) 'server normalizes code and computes net amount'
$cap=Need (Quote 'COURT10' $court 2) 'cap quote';Check ($cap.subtotal-eq240000-and$cap.discount-eq15000) 'percentage maximum cap enforced'
Check ((Quote 'COURT10' $second).Status-eq400) 'venue-specific coupon rejected at other venue of same owner'
Check ((Quote 'COURT10' $foreign).Status-eq400) 'owner coupon rejected at other owners venue'
Check ((Quote 'COURT10' $court 1 $owner).Status-eq403) 'only customer can quote discounts'
$exp=Campaign 'EXPIRED';$exp.fromDate=$today.AddDays(-5).ToString('yyyy-MM-dd');$exp.toDate=$today.AddDays(-1).ToString('yyyy-MM-dd');$null=Need (Save $exp) 'expired fixture';Check ((Quote 'EXPIRED').Status-eq400) 'expired coupon cannot quote'
$future=Campaign 'FUTURE';$future.fromDate=$today.AddDays(1).ToString('yyyy-MM-dd');$null=Need (Save $future) 'future fixture';Check ((Quote 'FUTURE').Status-eq400) 'future campaign not usable before start date'
$sport=Campaign 'SPORTONLY';$sport.sport='Bóng đá';$null=Need (Save $sport) 'sport fixture';Check ((Quote 'SPORTONLY').Status-eq400) 'sport restriction enforced'
$minimum=Campaign 'MINIMUM';$minimum.minimum=240000;$null=Need (Save $minimum) 'minimum fixture';Check ((Quote 'MINIMUM').Status-eq400) 'minimum subtotal enforced'
$wallet=Need (Api GET '/api/vouchers?search=COURT10&venueId=cong-thuong-api' $null $a) 'wallet'
Check ($wallet.total-eq1-and$wallet.items[0].myRemaining-eq1) 'wallet returns server remaining count and contextual search'
$inputBody=OrderInput $q;$tampered=@{}+$inputBody;$tampered.expectedDiscount=1
Check ((CreateOrder $tampered).Status-eq409) 'tampered expected discount cannot change charged amount'
Check ((Managed $v.id).used-eq0) 'failed discount validation does not consume quota'
$none=@{}+$inputBody;$none.voucherCode=$null;$none.expectedDiscount=12000
Check ((CreateOrder $none).Status-eq400) 'discount without coupon rejected'
$inputBody.total=1;$inputBody.discount=999999
$booking=Need (CreateOrder $inputBody) 'discount booking'
Check ($booking.subtotal-eq120000-and$booking.discount-eq12000-and$booking.total-eq108000) 'server ignores client total and stores discount snapshot'
Check ((CreateOrder $inputBody).Status-eq200) 'booking retry with same request replays without another redemption'
Check ((Managed $v.id).used-eq1) 'booking replay consumes one use only'
$changed=@{}+$inputBody;$changed.voucherCode='';$changed.expectedDiscount=0
Check ((CreateOrder $changed).Status-eq409) 'booking idempotency key cannot change coupon'
Check ((Quote 'COURT10').Status-eq400) 'per-customer quota enforced'
Check ((Quote 'COURT10' $court 1 $b).Status-eq200) 'other customer retains own usage allowance'
$edit=@{}+$body;$edit.requestId=[guid]::NewGuid().ToString();$edit.revision=$v.revision;$edit.value=15;$edit.title='Ưu đãi đã cập nhật'
$updated=Need (Api PUT "/api/vouchers/$($v.id)" $edit $owner) 'update conditions'
Check ((Api PUT "/api/vouchers/$($v.id)" $edit $owner).Status-eq200) 'edit retry is idempotent'
$stale=@{}+$edit;$stale.requestId=[guid]::NewGuid().ToString();$stale.value=20
Check ((Api PUT "/api/vouchers/$($v.id)" $stale $owner).Status-eq409) 'stale manager revision rejected'
$old=ReadOrder $booking.id
Check ($old.voucherTitle-eq'Ưu đãi COURT10'-and$old.discount-eq12000-and$old.total-eq108000) 'old order keeps discount and title after campaign edits'
Check ((CreateOrder $inputBody).Status-eq200) 'original create replay remains valid after campaign changes'
$staleInput=OrderInput $q;$staleInput.requestId=[guid]::NewGuid().ToString()
Check ((CreateOrder $staleInput $b).Status-eq409) 'stale quoted conditions cannot create new order'
$collected=Need (Api POST "/api/bookings/$($booking.id)/onsite-payment" @{revision=$old.revision} $owner) 'receipt'
Check ($collected.paid-and$collected.total-eq108000) 'cash receipt uses discounted payable amount'
$cancel=Need (Api POST "/api/bookings/$($booking.id)/cancellation" @{requestId=[guid]::NewGuid().ToString();revision=$collected.revision;reason='Cần đổi lịch chơi';expectedRefundAmount=102600} $a) 'cancel request'
Check ((Quote 'COURT10').Status-eq400) 'pending cancellation does not release usage early'
$cancelled=Need (Api POST "/api/bookings/$($booking.id)/cancellation/review" @{requestId=[guid]::NewGuid().ToString();revision=$cancel.revision;approve=$true;note='Đồng ý hủy theo chính sách'} $owner) 'approve cancellation'
Check ($cancelled.refundAmount-eq102600) 'refund calculated from paid amount after discount'
Check ((Managed $v.id).used-eq0-and(Quote 'COURT10').Status-eq200) 'approved cancellation releases global and customer coupon usage'
$fixed=Campaign 'FIXED20';$fixed.kind='amount';$fixed.value=20000;$fixed.minimum=120000
$f=Need (Save $fixed) 'fixed coupon';$fq=Need (Quote 'FIXED20') 'fixed quote';Check ($fq.discount-eq20000-and$fq.total-eq100000) 'fixed amount discount computed on server'
$pause=@{}+$fixed;$pause.requestId=[guid]::NewGuid().ToString();$pause.revision=$f.revision;$pause.active=$false;$null=Need (Api PUT "/api/vouchers/$($f.id)" $pause $owner) 'pause'
Check ((Quote 'FIXED20').Status-eq400) 'paused coupon cannot be applied'
$all=Campaign 'OWNALL';$all.venueId=$null;$null=Need (Save $all) 'owner-wide';Check ((Quote 'OWNALL' $second).Status-eq200-and(Quote 'OWNALL' $foreign).Status-eq400) 'owner-wide code limited to owned venues'
$race=Campaign 'GLOBAL1';$race.venueId=$null;$race.totalLimit=1;$race.perCustomerLimit=1;$rv=Need (Save $race $admin) 'global campaign'
$rq=Need (Quote 'GLOBAL1') 'race quote a';$rq2=Need (Quote 'GLOBAL1' $foreign 1 $b) 'race quote b';$left=OrderInput $rq;$right=OrderInput $rq2 $foreign
$statuses=@(ParallelOrders $left $right $a $b)
Check (@($statuses|Where-Object{$_-eq201}).Count-eq1-and@($statuses|Where-Object{$_-eq409}).Count-eq1) 'concurrent cross-venue bookings cannot overspend final global use'
Check ((Managed $rv.id $admin).used-eq1) 'global quota persisted once across venues'
$same=Campaign 'ONEPERSON';$same.venueId=$null;$same.totalLimit=5;$same.perCustomerLimit=1;$sv=Need (Save $same) 'customer race campaign'
$sq=Need (Quote 'ONEPERSON') 'same-customer quote';$left=OrderInput $sq;$right=OrderInput $sq $second
$statuses=@(ParallelOrders $left $right $a $a)
Check (@($statuses|Where-Object{$_-eq201}).Count-eq1-and@($statuses|Where-Object{$_-eq409}).Count-eq1) 'concurrent cross-venue orders cannot exceed per-customer use'
Check ((Managed $sv.id).used-eq1) 'per-customer concurrency persists one redemption'
$slot=Campaign 'SLOTCHECK';$slot.perCustomerLimit=2;$slot.totalLimit=5;$slotv=Need (Save $slot) 'slot rollback code';$slotq=Need (Quote 'SLOTCHECK') 'slot quote'
$conflict=@{}+$inputBody;$conflict.requestId=[guid]::NewGuid().ToString();$conflict.voucherCode='SLOTCHECK';$conflict.expectedDiscount=$slotq.discount;$conflict.expectedVoucherRevision=$slotq.revision
# The original slot was released by approved cancellation; reserve it, then attempt another coupon-bearing order.
$plain=@{}+$conflict;$plain.requestId=[guid]::NewGuid().ToString();$plain.Remove('voucherCode');$plain.Remove('expectedDiscount');$plain.Remove('expectedVoucherRevision');$null=Need (CreateOrder $plain) 'reserve released slot'
Check ((CreateOrder $conflict).Status-eq409) 'slot race fails atomically'
Check ((Managed $slotv.id).used-eq0) 'failed slot allocation does not consume coupon use'
Write-Output "Completed $script:checks voucher HTTP checks."
