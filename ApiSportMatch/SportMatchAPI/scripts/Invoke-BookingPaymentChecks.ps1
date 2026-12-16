param([string]$BaseUrl='http://127.0.0.1:5086')
$ErrorActionPreference='Stop';$script:checks=0
if($env:Testing__ExpectedDatabase -notmatch '^SportMatchPaymentChecks_[0-9a-f]{32}$'){throw 'Use Run-IsolatedBookingPaymentTests.ps1; direct checks against business data are blocked.'}

function Check($ok,$label){if(!$ok){throw "FAIL $label"};$script:checks++;Write-Output "PASS $label"}
function Api($method,$path,$body=$null,$token='') {
  $p=@{Method=$method;Uri="$BaseUrl$path";SkipHttpErrorCheck=$true;TimeoutSec=40}
  if($token){$p.Headers=@{Authorization="Bearer $token"}}
  if($null-ne$body){$p.Body=ConvertTo-Json -InputObject $body -Compress -Depth 15;$p.ContentType='application/json; charset=utf-8'}
  $r=Invoke-WebRequest @p;$d=$null;if($r.Content){try{$d=ConvertFrom-Json -InputObject $r.Content}catch{}}
  @{Status=[int]$r.StatusCode;Data=$d}
}
function Need($r,$label){if($r.Status-notin@(200,201)){throw "$label HTTP $($r.Status), body withheld"};$r.Data}
function Login($id){(Need (Api POST '/api/auth/login' @{identifier=$id;password='Demo1234'}) 'login').accessToken}
function ReadOrder($id,$token){Need (Api GET "/api/bookings/$id" $null $token) 'read booking'}
$customer=Login 'demo@nvh.vn';$otherCustomer=Login 'minhphat@nvh.demo';$owner=Login 'owner@nvh.demo';$other=Login 'other-owner@nvh.demo';$staff=Login '0909000001';$viewer=Login '0909000002'
$date=[datetime]::UtcNow.AddHours(7).Date.AddDays(2).ToString('yyyy-MM-dd')
$venues=Need (Api GET '/api/venues' $null $customer) 'venues';$venue=@($venues)[0];$vid=$venue.id
$availability=Need (Api GET "/api/venues/$vid/availability?date=$date" $null $customer) 'availability';$court=$availability.courts[0]
function NewOrder($hour,$method='onsite',$bankRevision=$null,$requestId=[guid]::NewGuid().ToString()) {
  $body=@{requestId=$requestId;courtId=$court.id;date=$date;startHour=$hour;hours=1;contactName='Khách kiểm tra chuyển khoản';contactPhone='0901234567';expectedHourlyPrice=120000;paymentMethod=$method}
  if($bankRevision){$body.expectedBankRevision=$bankRevision}
  Api POST '/api/bookings' $body $customer
}
function Upload($id,$token,$revision,$request,$path) {
  $r=Invoke-WebRequest -Uri "$BaseUrl/api/bookings/$id/proof" -Method Post -Headers @{Authorization="Bearer $token"} -Form @{requestId=$request;revision=$revision;file=(Get-Item -LiteralPath $path)} -SkipHttpErrorCheck -TimeoutSec 40
  [int]$r.StatusCode
}
$image=Join-Path $env:TEMP 'booking-payment-proof.jpg'
Copy-Item -LiteralPath 'D:\PTUDDD\test_do_an\assets\figma\c0697.png' -Destination $image
Check (Test-Path -LiteralPath $image) 'valid image fixture available'
Check ((Api GET '/api/owner/bank-account' $null $customer).Status-eq403) 'customer cannot read owner bank settings'
$options=Need (Api GET "/api/venues/$vid/payment-options" $null $customer) 'options';Check (!$options.transfer) 'transfer unavailable until bank setup'
Check ((NewOrder 8 transfer 'stale').Status-eq409) 'cannot create transfer without configured bank'
$cash=Need (NewOrder 8) 'cash booking';Check ($cash.paymentMethod-eq'onsite'-and$null-eq$cash.payment) 'onsite booking requires no proof'
Check ((Upload $cash.id $customer $cash.revision ([guid]::NewGuid().ToString()) $image)-eq409) 'onsite booking rejects proof'
$bank=@{bank='Ngân hàng kiểm tra';holder='CHU SAN';account='012345678901';enabled=$true;revision=''}
$saved=Need (Api PUT '/api/owner/bank-account' $bank $owner) 'save bank'
Check ($saved.enabled-and$saved.revision) 'owner bank settings saved with revision'
Check ((Api GET '/api/owner/bank-account' $null $other).Data.account-ne$saved.account) 'other owner cannot read owner bank settings'
Check ((Api PUT '/api/owner/bank-account' $bank $owner).Status-eq409) 'stale bank edit rejected'
$bad=@{}+$bank;$bad.account='abc';$bad.revision=$saved.revision
Check ((Api PUT '/api/owner/bank-account' $bad $owner).Status-eq400) 'invalid bank account rejected'
$options=Need (Api GET "/api/venues/$vid/payment-options" $null $customer) 'configured options';Check $options.transfer 'configured bank enables transfer'
$request=[guid]::NewGuid().ToString();$b=Need (NewOrder 9 transfer $saved.revision $request) 'transfer booking'
Check (!$b.paid-and$b.paymentState-eq'awaiting_proof'-and$b.payment.canUpload) 'new transfer awaits evidence, not paid'
Check ((NewOrder 9 transfer $saved.revision $request).Status-eq200) 'same create request replays safely'
Check ((NewOrder 9 onsite $null $request).Status-eq409) 'same create key cannot change method'
$bank.revision=$saved.revision;$bank.account='998877665544';$newBank=Need (Api PUT '/api/owner/bank-account' $bank $owner) 'change bank'
$snapshot=ReadOrder $b.id $customer
Check ($snapshot.payment.bankAccount.account-eq'012345678901') 'existing order retains original bank snapshot'
Check ((NewOrder 10 transfer $saved.revision).Status-eq409) 'stale bank quote cannot create new transfer'
$proof=[guid]::NewGuid().ToString()
Check ((Upload $b.id $otherCustomer $b.revision $proof $image)-eq404) 'other customer cannot attach evidence'
Check ((Upload $b.id $customer $b.revision $proof $image)-eq200) 'customer uploads and submits valid proof'
Check ((Upload $b.id $customer $b.revision $proof $image)-eq200) 'upload retry with same key is idempotent'
$pending=ReadOrder $b.id $customer
Check ($pending.paymentState-eq'pending'-and!$pending.paid-and!$pending.payment.canUpload) 'upload awaits review without collecting revenue'
Check (!$pending.canRequestCancellation) 'pending proof cannot bypass payment review through cancellation'
Check ((Api POST "/api/bookings/$($b.id)/cancellation" @{requestId=[guid]::NewGuid().ToString();revision=$pending.revision;reason='Tôi muốn hủy lịch'} $customer).Status-eq409) 'server blocks cancellation while proof pending'
Check ((Api POST "/api/bookings/$($b.id)/onsite-payment" @{revision=$pending.revision} $owner).Status-eq409) 'cash endpoint cannot collect transfer order'
Check ((Api GET "/api/booking-proofs/$proof" $null $otherCustomer).Status-eq404) 'private proof hidden from another customer'
Check ((Api GET "/api/booking-proofs/$proof" $null $other).Status-eq404) 'private proof hidden from another owner'
Check ((Api GET "/api/booking-proofs/$proof" $null $viewer).Status-eq404) 'schedule-only employee cannot read proof'
Check ((Api GET "/api/booking-proofs/$proof" $null $staff).Status-eq200) 'onsite employee can read proof'
$viewerOrder=ReadOrder $b.id $viewer
Check (!$viewerOrder.payment.canReview-and@($viewerOrder.payment.proofs).Count-eq0-and$null-eq$viewerOrder.payment.bankAccount) 'schedule-only response omits private payment details'
$decision=@{requestId=[guid]::NewGuid().ToString();revision=$pending.revision;approve=$false;note='Chưa thấy giao dịch, cần gửi ảnh rõ hơn'}
Check ((Api POST "/api/bookings/$($b.id)/payment-review" $decision $viewer).Status-eq404) 'schedule-only employee cannot review'
Check ((Api POST "/api/bookings/$($b.id)/payment-review" $decision $other).Status-eq404) 'other owner cannot review'
Check ((Api POST "/api/bookings/$($b.id)/payment-review" $decision $owner).Status-eq200) 'owner can reject with reason'
Check ((Api POST "/api/bookings/$($b.id)/payment-review" $decision $owner).Status-eq200) 'review retry is idempotent'
$rejected=ReadOrder $b.id $customer
Check ($rejected.paymentState-eq'rejected'-and$rejected.payment.canUpload-and!$rejected.paid-and$rejected.payment.reviewNote-eq$decision.note) 'customer sees rejection reason and can resubmit'
Check ((Upload $b.id $customer $pending.revision ([guid]::NewGuid().ToString()) $image)-eq409) 'stale upload revision rejected'
$proof2=[guid]::NewGuid().ToString()
Check ((Upload $b.id $customer $rejected.revision $proof2 $image)-eq200) 'customer can resubmit after rejection'
$ready=ReadOrder $b.id $staff
$accept=@{requestId=[guid]::NewGuid().ToString();revision=$ready.revision;approve=$true;note='Đã kiểm tra nhận đủ tiền trong ngân hàng'}
Check ((Api POST "/api/bookings/$($b.id)/payment-review" $accept $staff).Status-eq200) 'authorized employee confirms transfer'
Check ((Api POST "/api/bookings/$($b.id)/payment-review" $accept $staff).Status-eq200) 'approval retry does not collect twice'
$accept.requestId=[guid]::NewGuid().ToString()
Check ((Api POST "/api/bookings/$($b.id)/payment-review" $accept $owner).Status-eq409) 'second independent approval rejected'
$paid=ReadOrder $b.id $customer
Check ($paid.paid-and$paid.paymentState-eq'paid'-and!$paid.payment.canUpload-and@($paid.payment.proofs).Count-eq2) 'confirmed transfer is paid with evidence history'
Check ((Upload $b.id $customer $paid.revision ([guid]::NewGuid().ToString()) $image)-eq409) 'paid booking rejects additional evidence'
Check ((Api POST "/api/bookings/$($cash.id)/onsite-payment" @{revision=$cash.revision} $owner).Status-eq200) 'cash receipt remains functional'
$from=[datetime]::UtcNow.AddHours(7).Date.ToString('yyyy-MM-dd')
$report=Need (Api GET "/api/reports/summary?from=$from&to=$from" $null $owner) 'revenue'
Check ($report.collected-eq240000) 'revenue counts two receipts once, pending and rejected proof do not count'
$notices=Need (Api GET '/api/communication/notices?page=1&unread=false' $null $customer) 'notices'
Check (@($notices.items|Where-Object referenceId -eq $b.id).Count-ge3) 'customer receives payment lifecycle notices'
Write-Output "Completed $script:checks booking payment HTTP checks."
