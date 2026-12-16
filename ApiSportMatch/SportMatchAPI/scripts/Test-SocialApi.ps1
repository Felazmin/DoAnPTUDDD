param([string]$BaseUrl='http://localhost:5006',[switch]$TimeFixture,[string]$SqlServer='lpc:(local)')
. (Join-Path $PSScriptRoot 'Approve-TestVenue.ps1')
$ErrorActionPreference='Stop';$script:checks=0;$vid=$null;$script:people=@();$script:eventIds=@();$script:orders=@()
function Check($ok,$label){if(!$ok){throw "FAIL $label"};$script:checks++;Write-Output "PASS $label"}
function Call($method,$path,$body=$null,$token=''){
 $p=@{Method=$method;Uri="$BaseUrl$path";SkipHttpErrorCheck=$true;TimeoutSec=40};if($token){$p.Headers=@{Authorization="Bearer $token"}};if($null-ne$body){$p.Body=$body|ConvertTo-Json -Depth 12 -Compress;$p.ContentType='application/json; charset=utf-8'}
 for($i=0;$i-lt4;$i++){$r=Invoke-WebRequest @p;if([int]$r.StatusCode-ne429){break};Write-Output 'Waiting for fixture rate window...'|Out-Host;Start-Sleep -Seconds 22}
 $d=$null;if($r.Content){try{$d=$r.Content|ConvertFrom-Json}catch{}};@{Status=[int]$r.StatusCode;Data=$d;Content=$r.Content}
}
function Login($id){$r=Call POST '/api/auth/login' @{identifier=$id;password='Demo1234'};if($r.Status-ne200){throw 'Fixture login failed'};$r.Data.accessToken}
function Order($id,$token=$customer){(Call GET "/api/social/orders/$id" $null $token).Data}
function Event($id){(Call GET "/api/social/events/$id" $null $owner).Data}
function Action($o,$operation,$token,$extra=@{}){$body=@{requestId=[guid]::NewGuid().ToString();revision=$o.revision;note='Đã kiểm tra dữ liệu thử nghiệm'};foreach($k in $extra.Keys){$body[$k]=$extra[$k]};Call POST "/api/social/orders/$($o.id)/$operation" $body $token}
function NewEvent($court,$offset=7,$capacity=20,$hour=9){$date=$today.AddDays($offset).ToString('yyyy-MM-dd');$body=@{requestId=[guid]::NewGuid().ToString();venueId=$vid;title='Social Cầu Lông · Kiểm thử API';description='Buổi giao lưu và ghép đôi dành cho dữ liệu kiểm thử tự động.';start="${date}T$($hour.ToString('00')):00:00+07:00";minutes=90;capacity=$capacity;price=89000;active=$true;courtIds=@($court)};$r=Call POST '/api/social/events' $body $owner;if($r.Status-ne200){throw "Create event failed $($r.Status): $($r.Data.message)"};$script:eventIds+=$r.Data.id;@{Event=$r.Data;Body=$body}}
function Buy($e,$token=$customer,$quantity=1){$body=@{requestId=[guid]::NewGuid().ToString();eventId=$e.id;quantity=$quantity;contactName='Lê Minh Phát';contactPhone='0901234567';note='Đơn vé kiểm thử';consent=$true;expectedTotal=if($quantity-eq2){[int]$e.price*18/10}else{[int]$e.price}};$r=Call POST '/api/social/orders' $body $token;if($r.Status-eq201){$script:orders+=$r.Data.id};@{Result=$r;Body=$body}}
function Upload($o,$token=$customer,$file=$png,$requestId=([guid]::NewGuid().ToString())){
 $p=@{Method='POST';Uri="$BaseUrl/api/social/orders/$($o.id)/proof";Headers=@{Authorization="Bearer $token"};Form=@{requestId=$requestId;revision=$o.revision;file=(Get-Item -LiteralPath $file)};SkipHttpErrorCheck=$true;TimeoutSec=40}
 for($i=0;$i-lt4;$i++){$r=Invoke-WebRequest @p;if([int]$r.StatusCode-ne429){break};Write-Output 'Waiting for upload rate window...'|Out-Host;Start-Sleep -Seconds 22};$d=$null;if($r.Content){try{$d=$r.Content|ConvertFrom-Json}catch{}};@{Status=[int]$r.StatusCode;Data=$d;RequestId=$requestId}
}
function Paid($e){$b=Buy $e;$up=Upload $b.Result.Data;if($up.Status-ne200){throw 'Paid fixture upload failed'};$s=Action $up.Data.order 'submit-proof' $customer @{proofId=$up.Data.proofId};if($s.Status-ne200){throw 'Paid fixture submit failed'};$p=Action $s.Data 'payment-review' $owner @{approve=$true};if($p.Status-ne200){throw 'Paid fixture review failed'};$p.Data}
function Employee($permissions){$uid=[guid]::NewGuid().ToString();$phone='09'+(Get-Random -Minimum 10000000 -Maximum 99999999);$body=@{requestId=$uid;name='Nhân viên kiểm thử vé social';phone=$phone;position='Kiểm thử social';permissions=$permissions;venueIds=@($vid);active=$true;password='Demo1234'};$r=Call POST '/api/owner/employees' $body $owner;if($r.Status-ne200){throw 'Staff fixture failed'};$script:people+=@{Id=$uid;Body=$body};Login $phone}
function Sql($sql){$result=sqlcmd -S 'lpc:(local)' -E -C -d SportMatchDb -l 5 -Q "SET NOCOUNT ON; $sql" -h -1 -W -b;if($LASTEXITCODE-ne0){throw 'SQL fixture failed'};$result}
$today=[DateTimeOffset]::UtcNow.ToOffset([TimeSpan]::FromHours(7)).Date
$png='D:\PTUDDD\test_do_an\assets\figma\ae34c.png'
try{
 $owner=Login 'owner@nvh.demo';$other=Login 'other-owner@nvh.demo';$customer=Login 'demo@nvh.vn';$second=Login 'minhphat@nvh.demo'
 $venueBody=@{requestId=[guid]::NewGuid().ToString();name='Kiểm thử vé social API';address='Dữ liệu thử nghiệm social tại TP.HCM';sport='Cầu lông';phone='0901234567';openHour=0;closeHour=24;active=$true}
 $v=(Call POST '/api/owner/venues' $venueBody $owner).Data;$vid=$v.id;$courts=@();for($i=1;$i-le5;$i++){$v=(Call POST "/api/owner/venues/$vid/courts" @{name="Sân social thử $i";pricePerHour=120000;active=$true} $owner).Data};$courts=@($v.courts|Sort-Object id|ForEach-Object id)
 Approve-TestVenue $BaseUrl $owner $vid
 $full=Employee @('schedule','attendance','onsite','refund','reports');$viewer=Employee @('schedule');$attendant=Employee @('schedule','attendance')
 $fixture=NewEvent $courts[0] 7 2;$e=$fixture.Event
 Check ((Call POST '/api/social/events' $fixture.Body $customer).Status-eq403) 'customer cannot create event'
 Check ((Call POST '/api/social/events' $fixture.Body $full).Status-eq403) 'employee cannot create owner event'
 Check ((Call POST '/api/social/events' $fixture.Body $owner).Status-eq200) 'same event creation safely replays'
 $wrong=@{}+$fixture.Body;$wrong.requestId=[guid]::NewGuid().ToString();Check ((Call POST '/api/social/events' $wrong $other).Status-eq404) 'other owner cannot allocate this venue'
 Check ((Call POST '/api/social/events' $wrong $owner).Status-eq409) 'event cannot overlap its court reservation'
 $date=$today.AddDays(7).ToString('yyyy-MM-dd');$availability=(Call GET "/api/venues/$vid/availability?date=$date").Data
 Check (!(($availability.courts|Where-Object id -eq $courts[0]).slots|Where-Object hour -eq 9).available) 'social event blocks normal court booking slot'
 $block=((Call GET '/api/owner/venues' $null $owner).Data|Where-Object id -eq $vid).blocks|Where-Object courtId -eq $courts[0]|Select-Object -First 1
 Check ((Call DELETE "/api/owner/venues/$vid/blocks/$($block.id)?revision=$([uri]::EscapeDataString($block.revision))" $null $owner).Status-eq409) 'owner cannot directly remove event-owned time block'
 $buy=Buy $e $customer 2;$o=$buy.Result.Data
 Check ($buy.Result.Status-eq201-and$o.total-eq160200-and$o.quantity-eq2) 'two social tickets get exact ten percent discount'
 Check ($null-eq$o.qr-and$null-eq$o.paidAt) 'new order never exposes unpaid QR'
 Check ((Call POST '/api/social/orders' $buy.Body $customer).Status-eq200) 'same purchase replays without reserving twice'
 Check ((Buy $e $second).Result.Status-eq409) 'sold out event rejects extra seats'
 Check ((Call GET "/api/social/orders/$($o.id)" $null $second).Status-eq404) 'other customer cannot read order'
 Check ((Call GET "/api/social/orders/$($o.id)" $null $other).Status-eq404) 'other owner cannot read order'
 $r=Action $o 'cancellation' $customer;Check ($r.Status-eq200-and(Event $e.id).remaining-eq0) 'cancellation request does not immediately return seats'
 $c=Action $r.Data 'cancellation-review' $owner @{approve=$true};Check ($c.Status-eq200-and$c.Data.cancelled-and(Event $e.id).remaining-eq2) 'approved cancellation returns all seats'
 Check ($c.Data.refundAmount-eq0-and$c.Data.refundedAt-eq$null) 'unpaid cancellation never fabricates refund'
 Check ((Action $c.Data 'refund' $full @{method='cash';reference='REF-test-unpaid'}).Status-eq409) 'cannot refund money not confirmed received'
 $raceFixture=NewEvent $courts[1] 7 2;$raceEvent=$raceFixture.Event
 $a=(Buy $e $customer).Body;$a.eventId=$raceEvent.id;$a.quantity=2;$a.expectedTotal=160200;$a.requestId=[guid]::NewGuid().ToString();$b=@{}+$a;$b.requestId=[guid]::NewGuid().ToString()
 $send={param($url,$token,$body)$r=Invoke-WebRequest -Method POST -Uri $url -Headers @{Authorization="Bearer $token"} -Body $body -ContentType 'application/json; charset=utf-8' -SkipHttpErrorCheck -TimeoutSec 40;[int]$r.StatusCode}
 $jobs=@(Start-ThreadJob -ScriptBlock $send -ArgumentList "$BaseUrl/api/social/orders",$customer,($a|ConvertTo-Json -Compress);Start-ThreadJob -ScriptBlock $send -ArgumentList "$BaseUrl/api/social/orders",$second,($b|ConvertTo-Json -Compress));$codes=@($jobs|Wait-Job|Receive-Job);$jobs|Remove-Job
 Check (@($codes|Where-Object{$_-eq201}).Count-eq1-and@($codes|Where-Object{$_-eq409}).Count-eq1) 'two customers racing last seats have exactly one winner'
 $proofEvent=(NewEvent $courts[2]).Event;$buy=Buy $proofEvent;$o=$buy.Result.Data
 Check ((Action $o 'submit-proof' $customer).Status-eq400) 'complete without image rejected'
 $up=Upload $o;Check ($up.Status-eq200-and$up.Data.order.paymentState-eq'awaiting_proof') 'upload alone remains awaiting proof completion'
 Check ((Upload $o $customer $png $up.RequestId).Status-eq200) 'same image upload safely replays'
 $proofKey=$up.Data.proofId
 Check ((Call GET "/api/social/proofs/$proofKey").Status-eq401) 'proof cannot be read anonymously'
 Check ((Call GET "/api/social/proofs/$proofKey" $null $owner).Status-eq404) 'owner cannot read image before customer submits'
 Check ((Call GET "/api/social/proofs/$proofKey" $null $second).Status-eq404) 'other customer cannot read image'
 $submitted=Action $up.Data.order 'submit-proof' $customer @{proofId=$proofKey};Check ($submitted.Status-eq200-and$submitted.Data.paymentState-eq'pending') 'complete sends proof for manual review'
 Check ((Call GET "/api/social/proofs/$proofKey" $null $owner).Status-eq200) 'owner reads submitted private proof'
 Check ((Call GET "/api/social/proofs/$proofKey" $null $viewer).Status-eq404) 'schedule-only employee cannot read payment proof'
 Check ((Call GET "/api/social/proofs/$proofKey" $null $full).Status-eq200) 'onsite employee may read submitted payment proof'
 Check ((Action $submitted.Data 'payment-review' $viewer @{approve=$true}).Status-eq403) 'schedule-only employee cannot confirm money'
 Check ((Action $submitted.Data 'payment-review' $customer @{approve=$true}).Status-eq403) 'customer cannot approve own payment'
 if($TimeFixture){$oid=[guid]$o.id;$null=Sql "UPDATE SocialOrders SET Deadline=DATEADD(minute,-1,SYSDATETIMEOFFSET()) WHERE Id='$oid';";Check ((Order $o.id).paymentState-eq'pending'-and!(Order $o.id).cancelled) 'submitted pending proof survives old hold deadline'}
 $current=Order $o.id;$rejected=Action $current 'payment-review' $full @{approve=$false};Check ($rejected.Status-eq200-and$rejected.Data.paymentState-eq'rejected'-and[DateTimeOffset]$rejected.Data.deadline-gt[DateTimeOffset]::UtcNow) 'rejection opens a new bounded proof deadline'
 $up2=Upload $rejected.Data;$sub2=Action $up2.Data.order 'submit-proof' $customer @{proofId=$up2.Data.proofId};$paid=Action $sub2.Data 'payment-review' $full @{approve=$true};$o=$paid.Data
 Check ($paid.Status-eq200-and$o.paidAt-and$o.qr) 'only confirmed money enables ticket QR'
 Check ($o.proofFiles.Count-eq2) 'replaced submitted proofs stay in history'
 Check ((Action $o 'payment-review' $full @{approve=$true}).Status-eq409) 'another confirmation cannot count money twice'
 Check ((Action $o 'check-in' $attendant @{code=$o.qr}).Status-eq409) 'check-in outside event window rejected'
 $cancel=Action $o 'cancellation' $customer;Check ($cancel.Status-eq200-and$null-eq$cancel.Data.qr) 'pending cancellation suppresses usable QR'
 $denied=Action $cancel.Data 'cancellation-review' $owner @{approve=$false};Check ($denied.Status-eq200-and$denied.Data.cancelled-eq$false-and$denied.Data.qr) 'rejected cancellation retains paid ticket'
 $again=Action $denied.Data 'cancellation' $customer;$cancelled=Action $again.Data 'cancellation-review' $owner @{approve=$true};$o=$cancelled.Data
 Check ($cancelled.Status-eq200-and$o.cancelled-and$o.refundAmount-eq$o.total-and$null-eq$o.refundedAt) 'approved paid cancellation queues full refund without claiming bank transfer'
 Check ((Action $o 'refund' $attendant @{method='transfer';reference='SOCIAL-REF-TEST'}).Status-eq403) 'attendance employee cannot record refunds'
 $refundBody=@{requestId=[guid]::NewGuid().ToString();revision=$o.revision;method='transfer';reference='SOCIAL-REF-TEST'};$refunded=Call POST "/api/social/orders/$($o.id)/refund" $refundBody $full
 Check ($refunded.Status-eq200-and$refunded.Data.refundedAt) 'authorized employee records external refund'
 Check ((Call POST "/api/social/orders/$($o.id)/refund" $refundBody $full).Status-eq200) 'same refund safely replays'
 Check ((Action $refunded.Data 'refund' $full @{method='cash';reference='OTHER-REF-TEST'}).Status-eq409) 'different request cannot record second refund'
 $report=(Call GET "/api/reports/revenue?from=$($today.ToString('yyyy-MM-dd'))&to=$($today.ToString('yyyy-MM-dd'))&venue=$vid" $null $owner).Data
 Check ($report.collected-eq89000-and$report.refunded-eq89000-and$report.net-eq0) 'social receipt and refund appear once in venue revenue'
 Check (@($report.rows|Where-Object source -eq social).Count-eq2) 'revenue distinguishes social rows from court bookings'
 $eventBody=@{}+$raceFixture.Body;$eventBody.requestId=[guid]::NewGuid().ToString();$eventBody.venueId=$vid;$eventBody.start=$proofEvent.start;$eventBody.courtIds=@($courts[2]);$eventBody.revision=(Event $proofEvent.id).revision;$eventBody.price=99000
 Check ((Call PUT "/api/social/events/$($proofEvent.id)" $eventBody $owner).Status-eq409) 'event with order history cannot rewrite agreed price'
 $ending=(NewEvent $courts[3] 7 10).Event;$paidEnding=Paid $ending;$holdEnding=(Buy $ending).Result.Data;$upEnd=Upload $holdEnding;$pendEnd=Action $upEnd.Data.order 'submit-proof' $customer @{proofId=$upEnd.Data.proofId}
 $eventBefore=Event $ending.id;$eventCancelBody=@{requestId=[guid]::NewGuid().ToString();revision=$eventBefore.revision;note='Ban tổ chức hủy buổi thử nghiệm'};$eventCancelled=Call POST "/api/social/events/$($ending.id)/cancel" $eventCancelBody $owner
 Check ($eventCancelled.Status-eq200-and(Order $paidEnding.id).refundAmount-eq89000) 'organizer cancellation queues paid ticket refunds'
 Check ((Order $holdEnding.id).cancelled) 'organizer cancellation closes pending-proof ticket too'
 $latePaid=Action (Order $holdEnding.id) 'payment-review' $owner @{approve=$true};Check ($latePaid.Status-eq200-and$latePaid.Data.refundAmount-eq89000-and$latePaid.Data.cancelled) 'late money confirmation after event cancellation queues refund without reviving ticket'
 $avail=(Call GET "/api/venues/$vid/availability?date=$date").Data
 Check ((($avail.courts|Where-Object id -eq $courts[3]).slots|Where-Object hour -eq 9).available) 'organizer cancellation releases court time blocks'
 Check ((Call POST "/api/social/events/$($ending.id)/cancel" $eventCancelBody $owner).Status-eq200) 'same organizer cancellation safely replays'
 if($TimeFixture){
  $exp=(NewEvent $courts[3] 8 2).Event;$held=Buy $exp $customer 2;$oid=[guid]$held.Result.Data.id;$null=Sql "UPDATE SocialOrders SET Deadline=DATEADD(minute,-1,SYSDATETIMEOFFSET()) WHERE Id='$oid';"
  $expired=$false;for($i=0;$i-lt9;$i++){$value=Sql "SELECT COUNT(*) FROM SocialOrders WHERE Id='$oid' AND CancelledAt IS NOT NULL AND CancellationState='expired';";if(($value|Out-String).Trim()-eq'1'){$expired=$true;break};Write-Output 'Waiting for server expiry worker...'|Out-Host;Start-Sleep -Seconds 5}
  Check $expired 'server worker expires unpaid order without opening customer app'
  Check ((Event $exp.id).remaining-eq2) 'expiry returns all reserved seats'
  $old=Call POST '/api/social/orders' $held.Body $customer;Check ($old.Status-eq200-and$old.Data.cancelled) 'retrying expired purchase never revives its seat hold'
  $draft=(Buy $exp).Result.Data;$upload=Upload $draft;$did=[guid]$draft.id;$null=Sql "UPDATE SocialOrders SET Deadline=DATEADD(minute,-1,SYSDATETIMEOFFSET()) WHERE Id='$did';"
  $expiredDraft=Order $draft.id;Check ($expiredDraft.cancelled-and$expiredDraft.expired) 'upload without complete still auto-expires'
  Check ((Action $expiredDraft 'submit-proof' $customer @{proofId=$upload.Data.proofId}).Status-eq409) 'proof cannot be submitted after expiry'
  $checkEvent=(NewEvent $courts[4] 7 10).Event;$check=Paid $checkEvent;$oid=[guid]$check.id;$null=Sql "UPDATE SocialOrders SET Start=DATEADD(minute,-5,SYSDATETIMEOFFSET()) WHERE Id='$oid';"
  $check=Order $check.id;Check ((Action $check 'check-in' $viewer @{code=$check.qr}).Status-eq403) 'no attendance permission blocks QR check-in'
  Check ((Action $check 'check-in' $attendant @{code='SM-SOC:wrong-code'}).Status-eq400) 'forged QR rejected inside actual time window'
  $checkBody=@{requestId=[guid]::NewGuid().ToString();revision=$check.revision;code=$check.qr};$checked=Call POST "/api/social/orders/$oid/check-in" $checkBody $attendant
  Check ($checked.Status-eq200-and$checked.Data.checkedInAt) 'attendance employee validates QR and checks in paid ticket'
  Check ((Call POST "/api/social/orders/$oid/check-in" $checkBody $attendant).Status-eq200) 'same QR check-in safely replays'
  Check ((Action $checked.Data 'check-in' $attendant @{code=$check.qr}).Status-eq409) 'new request cannot check in same ticket twice'
  Check ((Action $checked.Data 'cancellation' $customer).Status-eq409) 'checked-in ticket cannot request cancellation'
 }

 $cancelledList=(Call GET '/api/social/orders?state=cancelled' $null $customer).Data
 Check (@($cancelledList.items|Where-Object{!$_.cancelled}).Count-eq0) 'cancelled filter is applied on server before pagination'
 Check ((Call GET '/api/social/orders?state=wrong' $null $customer).Status-eq400) 'unknown ticket filter rejected'
 $currentCourt=((Call GET '/api/owner/venues' $null $owner).Data|Where-Object id -eq $vid).courts|Where-Object id -eq $courts[2]
 $closedCourt=Call PUT "/api/owner/venues/$vid/courts/$($currentCourt.id)" @{name=$currentCourt.name;pricePerHour=$currentCourt.pricePerHour;active=$false;revision=$currentCourt.revision} $owner
 Check ((Event $proofEvent.id).canBuy-eq$false-and(Buy $proofEvent).Result.Status-eq409) 'closing an allocated court stops new social sales'
 $currentCourt=$closedCourt.Data.courts|Where-Object id -eq $courts[2]
 $null=Call PUT "/api/owner/venues/$vid/courts/$($currentCourt.id)" @{name=$currentCourt.name;pricePerHour=$currentCourt.pricePerHour;active=$true;revision=$currentCourt.revision} $owner
 if($TimeFixture){
  $proofOrder=(Buy (Event $proofEvent.id)).Result.Data
  $defaultRoot=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../App_Data/uploads'))
  $orphan=[guid]::NewGuid();$orphanPath=Join-Path $defaultRoot ($orphan.ToString('N')+'.bin')
  $cfg=Get-Content (Join-Path $PSScriptRoot '../appsettings.json') -Raw|ConvertFrom-Json
  if(!$cfg.Media.Root-or[IO.Path]::GetFullPath($cfg.Media.Root)-eq$defaultRoot){
   Copy-Item -LiteralPath $png -Destination $orphanPath
   $recovered=Upload $proofOrder $customer $png $orphan.ToString()
   Check ($recovered.Status-eq200-and$recovered.Data.proofId-eq$orphan.ToString()) 'identical unreferenced file recovers after uncertain SQL commit'
   $different=[guid]::NewGuid();$differentPath=Join-Path $defaultRoot ($different.ToString('N')+'.bin')
   [IO.File]::WriteAllBytes($differentPath,[byte[]]@(1,2,3))
   try{Check ((Upload $recovered.Data.order $customer $png $different.ToString()).Status-eq409) 'recovery never overwrites a different stored file'}finally{Remove-Item -LiteralPath $differentPath}
  }
 }

 Check ((Call GET '/api/social/orders?page=0' $null $customer).Status-eq400) 'invalid page rejected'
}finally{
 foreach($p in $script:people){$current=(Call GET '/api/owner/employees' $null $owner).Data|Where-Object id -eq $p.Id;if($current){$close=@{}+$p.Body;$close.Remove('password');$close.revision=$current.revision;$close.active=$false;$null=Call PUT "/api/owner/employees/$($p.Id)" $close $owner}}
 if($vid){$current=(Call GET '/api/owner/venues' $null $owner).Data|Where-Object id -eq $vid;if($current){$close=@{}+$venueBody;$close.active=$false;$close.revision=$current.revision;$null=Call PUT "/api/owner/venues/$vid" $close $owner}}
}
Write-Output "Completed $script:checks social SQL/API checks. Venue and test staff inactive; evidence and transactions retained."
