# Requires PowerShell 7. Creates an isolated venue; never prints tokens or response bodies.
param(
 [string]$BaseUrl='http://localhost:5007',
 [switch]$TimeFixture,
 [string]$SqlServer='lpc:(local)',
 [string]$Database='SportMatchDb'
)
$ErrorActionPreference='Stop'
$script:checks=0; $script:failures=@(); $vid=$null
$script:events=@(); $script:staff=@()
$helper=Join-Path $PSScriptRoot 'Approve-TestVenue.ps1'
if(!(Test-Path -LiteralPath $helper)){throw 'Run from API scripts directory with Approve-TestVenue.ps1 present.'}
. $helper
function Check($ok,[string]$label){
 $script:checks++
 if($ok){Write-Host "PASS $label"}else{$script:failures+=$label;Write-Host "FAIL $label"}
}
function Call($method,$path,$body=$null,$token=''){
 $p=@{Method=$method;Uri="$BaseUrl$path";SkipHttpErrorCheck=$true;TimeoutSec=45}
 if($token){$p.Headers=@{Authorization="Bearer $token"}}
 if($null-ne$body){$p.Body=ConvertTo-Json -InputObject $body -Depth 15 -Compress;$p.ContentType='application/json; charset=utf-8'}
 for($i=0;$i-lt4;$i++){$r=Invoke-WebRequest @p;if([int]$r.StatusCode-ne429){break};Start-Sleep -Seconds 22}
 $d=$null;if($r.Content){try{$d=ConvertFrom-Json -InputObject $r.Content}catch{}}
 @{Status=[int]$r.StatusCode;Data=$d}
}
function Need($r,$codes,$label){if($r.Status-notin$codes){throw "$label HTTP $($r.Status) (body withheld)"};$r.Data}
function Login($identifier){(Need (Call POST '/api/auth/login' @{identifier=$identifier;password='Demo1234'}) @(200) 'fixture login').accessToken}
function Event($id){Need (Call GET "/api/tournaments/events/$id" $null $owner) @(200) 'read event'}
function Order($id,$token=$customer){Need (Call GET "/api/tournaments/orders/$id" $null $token) @(200) 'read order'}
function EventBody($court,$day=7,$capacity=4,$hour=9){
 @{requestId=[guid]::NewGuid().ToString();venueId=$vid;title='Tournament regression fixture';description='Isolated tournament API integration regression fixture.';start="$($today.AddDays($day).ToString('yyyy-MM-dd'))T$($hour.ToString('00')):00:00+07:00";minutes=120;capacity=$capacity;price=89000;active=$true;courtIds=@($court)}
}
function CreateEvent($body){$e=Need (Call POST '/api/tournaments/events' $body $owner) @(200,201) 'create tournament';$script:events+=$e.id;$e}
function BuyBody($e){
 @{requestId=[guid]::NewGuid().ToString();eventId=$e.id;quantity=1;teamName='Regression Team';partnerName='Regression Partner';birthYear=1995;email='private-buyer@example.com';skillLevel='3.5';acceptedTerms=$true;contactName='Regression Buyer';contactPhone='0901234567';note='Private buyer note';consent=$true;expectedTotal=89000}
}
function Action($o,$action,$token,$extra=@{}){
 $b=@{requestId=[guid]::NewGuid().ToString();revision=$o.revision;note='Regression action reason'}
 foreach($k in $extra.Keys){$b[$k]=$extra[$k]};Call POST "/api/tournaments/orders/$($o.id)/$action" $b $token
}
function MatchAction($m,$action,$token,$extra=@{}){
 $b=@{requestId=[guid]::NewGuid().ToString();revision=$m.revision;note='Regression match action reason'}
 foreach($k in $extra.Keys){$b[$k]=$extra[$k]};Call POST "/api/tournaments/matches/$($m.id)/$action" $b $token
}
function Paid($e,$token=$customer){
 $o=Need (Call POST '/api/tournaments/orders' (BuyBody $e) $token) @(201) 'paid fixture registration'
 $p=@{Method='POST';Uri="$BaseUrl/api/tournaments/orders/$($o.id)/proof";Headers=@{Authorization="Bearer $token"};Form=@{requestId=[guid]::NewGuid().ToString();revision=$o.revision;file=(Get-Item -LiteralPath $png)};SkipHttpErrorCheck=$true;TimeoutSec=45}
 for($i=0;$i-lt4;$i++){$r=Invoke-WebRequest @p;if([int]$r.StatusCode-ne429){break};Start-Sleep -Seconds 22}
 if([int]$r.StatusCode-ne200){throw "proof fixture HTTP $($r.StatusCode)"};$up=$r.Content|ConvertFrom-Json
 $o=Need (Action $up.order 'submit-proof' $token @{proofId=$up.proofId}) @(200) 'submit proof fixture'
 Need (Action $o 'payment-review' $owner @{approve=$true}) @(200) 'approve payment fixture'
}
function Race($requests){
 $gate=[System.Threading.ManualResetEventSlim]::new($false)
 $send={param($url,$token,$json,$gate)$gate.Wait();$p=@{Uri=$url;Method='POST';Body=$json;ContentType='application/json; charset=utf-8';SkipHttpErrorCheck=$true;TimeoutSec=45};if($token){$p.Headers=@{Authorization="Bearer $token"}};$r=Invoke-WebRequest @p;[int]$r.StatusCode}
 $jobs=@();try{
  foreach($q in $requests){$jobs+=Start-ThreadJob -ScriptBlock $send -ArgumentList "$BaseUrl$($q.path)",$q.token,($q.body|ConvertTo-Json -Depth 10 -Compress),$gate}
  $gate.Set();@($jobs|Wait-Job|Receive-Job -ErrorAction Stop)
 }finally{$jobs|Remove-Job -Force;$gate.Dispose()}
}
function Privacy($value,$label){
 $json=ConvertTo-Json -InputObject $value -Depth 20 -Compress
 Check ($json-notmatch '(?i)"(?:contactPhone|contactName|email|birthYear|qr|qrSecret|proofFiles|proofId|currentProofId|draftProofId|customerId|buyerPhone)"\s*:' -and $json-notmatch 'private-buyer@example.com|0901234567|SM-TOUR|SM-SOC') $label
}
function Sql($query){
 # Only caller-generated GUIDs from this run are interpolated into fixture SQL.
 $sqlOutput=sqlcmd -S $SqlServer -E -C -I -d $Database -l 5 -Q "SET NOCOUNT ON; $query" -b 2>&1
 if($LASTEXITCODE-ne0){Write-Host ($sqlOutput -join [Environment]::NewLine);throw 'Time fixture SQL failed'}
}
function Employee($permissions){
 $uid=[guid]::NewGuid().ToString();$phone='09'+(Get-Random -Minimum 10000000 -Maximum 99999999)
 $body=@{requestId=$uid;name='Tournament regression employee';phone=$phone;position='Regression';permissions=$permissions;venueIds=@($vid);active=$true;password='Demo1234'}
 $null=Need (Call POST '/api/owner/employees' $body $owner) @(200) 'create scoped employee'
 $script:staff+=@{id=$uid;body=$body};Login $phone
}

$today=[DateTimeOffset]::UtcNow.ToOffset([TimeSpan]::FromHours(7)).Date
$png='D:\PTUDDD\test_do_an\assets\figma\ae34c.png'
try{
 $null=Need (Call GET '/health/database') @(200) 'database readiness'
 $owner=Login 'owner@nvh.demo';$customer=Login 'demo@nvh.vn';$second=Login 'minhphat@nvh.demo'
 $venueBody=@{requestId=[guid]::NewGuid().ToString();name='Tournament lifecycle isolated venue';address='Isolated lifecycle fixtures TP HCM';sport='Cầu lông';phone='0901234567';openHour=0;closeHour=24;active=$true}
 $v=Need (Call POST '/api/owner/venues' $venueBody $owner) @(200,201) 'create venue';$vid=$v.id
 for($i=1;$i-le2;$i++){$v=Need (Call POST "/api/owner/venues/$vid/courts" @{name="Lifecycle court $i";pricePerHour=120000;active=$true} $owner) @(200) 'create court'}
 $courts=@($v.courts|Sort-Object id|ForEach-Object id)
 Approve-TestVenue $BaseUrl $owner $vid
 $scheduler=Employee @('schedule')
 $e=CreateEvent (EventBody $courts[0] 15 4)
 $o=Need (Call POST '/api/tournaments/orders' (BuyBody $e) $customer) @(201) 'register lifecycle team'
 $proofKey=[guid]::NewGuid().ToString()
 $up=Invoke-WebRequest -Method POST -Uri "$BaseUrl/api/tournaments/orders/$($o.id)/proof" -Headers @{Authorization="Bearer $customer"} -Form @{requestId=$proofKey;revision=$o.revision;file=(Get-Item -LiteralPath $png)} -SkipHttpErrorCheck
 Check ([int]$up.StatusCode-eq200) 'draft proof image uploaded'
 $up=$up.Content|ConvertFrom-Json;$o=$up.order
 Check ($o.paymentState-eq'awaiting_proof'-and!$o.qr) 'upload alone never means submitted or paid'
 Check ((Call GET "/api/tournaments/proofs/$proofKey" $null $owner).Status-eq404) 'owner cannot inspect unsubmitted draft proof'
 $o=Need (Action $o 'submit-proof' $customer @{proofId=$proofKey}) @(200) 'submit proof'
 Check ($o.paymentState-eq'pending'-and!$o.qr) 'submitted evidence awaits manual receipt review without QR'
 Check ((Call GET "/api/tournaments/proofs/$proofKey" $null $scheduler).Status-eq404) 'schedule permission cannot read submitted private proof'
 if($TimeFixture){
  $oid=[guid]$o.id
  Sql "UPDATE TournamentOrders SET Deadline=DATEADD(minute,-1,SYSDATETIMEOFFSET()) WHERE Id='$oid';"
  $o=Order $o.id
  Check (!$o.cancelled-and$o.paymentState-eq'pending') 'submitted proof survives previous upload deadline'
 }
 $o=Need (Action $o 'payment-review' $owner @{approve=$false}) @(200) 'reject proof'
 Check ($o.paymentState-eq'rejected'-and[DateTimeOffset]$o.deadline-gt[DateTimeOffset]::UtcNow) 'rejection issues a fresh bounded upload deadline'
 $proofKey2=[guid]::NewGuid().ToString()
 $up=Invoke-WebRequest -Method POST -Uri "$BaseUrl/api/tournaments/orders/$($o.id)/proof" -Headers @{Authorization="Bearer $customer"} -Form @{requestId=$proofKey2;revision=$o.revision;file=(Get-Item -LiteralPath $png)} -SkipHttpErrorCheck
 if([int]$up.StatusCode-ne200){throw 'Replacement proof upload failed'};$up=$up.Content|ConvertFrom-Json
 $o=Need (Action $up.order 'submit-proof' $customer @{proofId=$proofKey2}) @(200) 'resubmit proof'
 $o=Need (Action $o 'payment-review' $owner @{approve=$true}) @(200) 'approve receipt'
 Check ($o.paymentState-eq'paid'-and$o.qr-like'SM-TOUR:*'-and@($o.proofFiles).Count-eq2) 'only confirmed receipt enables QR and preserves proof history'
 Check ((Action $o 'check-in' $owner @{code=$o.qr}).Status-eq409) 'confirmed QR cannot check in outside event time window'
 if($TimeFixture){
  $oid=[guid]$o.id;$eid=[guid]$e.id
  Sql "UPDATE TournamentOrders SET Start=DATEADD(minute,5,SYSDATETIMEOFFSET()) WHERE Id='$oid'; UPDATE TournamentEvents SET Start=DATEADD(minute,5,SYSDATETIMEOFFSET()) WHERE Id='$eid';"
  $o=Order $o.id
  Check ((Action $o 'check-in' $owner @{code='SM-TOUR:forged'}).Status-in@(400,409)) 'forged tournament QR rejected'
  Check ((Action $o 'check-in' $scheduler @{code=$o.qr}).Status-eq403) 'schedule-only staff cannot check in'
  $check=@{requestId=[guid]::NewGuid().ToString();revision=$o.revision;code=$o.qr}
  $checked=Need (Call POST "/api/tournaments/orders/$($o.id)/check-in" $check $owner) @(200) 'valid tournament check in'
  Check ([bool]$checked.checkedInAt) 'valid check-in recorded on SQL'
  Check ((Call POST "/api/tournaments/orders/$($o.id)/check-in" $check $owner).Status-eq200) 'same check-in request replays'
  Check ((Action $checked 'check-in' $owner @{code=$checked.qr}).Status-eq409) 'new request cannot check in twice'
 }
 $refundEvent=CreateEvent (EventBody $courts[1] 16 4)
 $paid=Paid $refundEvent
 $opponent=Paid $refundEvent $second
 $planned=Need (Call POST "/api/tournaments/events/$($refundEvent.id)/matches" @{requestId=[guid]::NewGuid().ToString();first=$paid.id;second=$opponent.id;start=$refundEvent.start;courtId=$courts[1]} $owner) @(201) 'scheduled cancellation fixture'
 $requested=Need (Action $paid 'cancellation' $customer) @(200) 'request cancellation'
 Check (!$requested.cancelled-and!$requested.qr-and(Event $refundEvent.id).remaining-eq2) 'cancellation request suppresses QR but retains team capacity'
 $cancelled=Need (Action $requested 'cancellation-review' $owner @{approve=$true}) @(200) 'approve cancellation'
 Check ($cancelled.cancelled-and$cancelled.refundAmount-eq89000-and!$cancelled.refundedAt-and(Event $refundEvent.id).remaining-eq3) 'approved cancellation returns capacity and queues manual refund'
 $after=Need (Call GET "/api/tournaments/events/$($refundEvent.id)/matches" $null $owner) @(200) 'matches after team cancellation'
 $cancelledMatch=$after.items|Where-Object id -eq $planned.id
 Check ($cancelledMatch.state-eq'cancelled'-and@($cancelledMatch.audit|Where-Object kind -eq 'auto_cancel').Count-eq1) 'approved team cancellation closes future matches with audit'
 Check ((Action $cancelled 'refund' $scheduler @{method='transfer';reference='REF-TEST-001'}).Status-eq403) 'schedule-only employee cannot record refund'
 $ref=@{requestId=[guid]::NewGuid().ToString();revision=$cancelled.revision;method='transfer';reference='REF-TEST-001';note='Manual test refund acknowledged'}
 $refunded=Need (Call POST "/api/tournaments/orders/$($cancelled.id)/refund" $ref $owner) @(200) 'record manual refund'
 Check ([bool]$refunded.refundedAt) 'actual manual refund recorded separately'
 Check ((Call POST "/api/tournaments/orders/$($cancelled.id)/refund" $ref $owner).Status-eq200) 'same refund request replays'
 Check ((Action $refunded 'refund' $owner @{method='transfer';reference='REF-TEST-002'}).Status-eq409) 'different request cannot refund twice'
 $date=$today.ToString('yyyy-MM-dd');$report=Need (Call GET "/api/reports/revenue?from=$date&to=$date&venue=$vid" $null $owner) @(200) 'tournament receipt report'
 $rows=@($report.rows|Where-Object bookingId -eq $cancelled.id)
 Check (@($rows|Where-Object { $_.kind -eq 'receipt' }).Count-eq1-and@($rows|Where-Object { $_.kind -eq 'refund' }).Count-eq1-and@($rows|Where-Object { $_.source -ne 'tournament' }).Count-eq0) 'reports include tournament receipt and refund exactly once'
 if($TimeFixture){
  $workerEvent=CreateEvent (EventBody $courts[0] 18 4)
  $held=Need (Call POST '/api/tournaments/orders' (BuyBody $workerEvent) $customer) @(201) 'worker-only expiration fixture';$hid=[guid]$held.id
  Sql "UPDATE TournamentOrders SET Deadline=DATEADD(minute,-1,SYSDATETIMEOFFSET()) WHERE Id='$hid';"
  $done=$false
  for($i=0;$i-lt10;$i++){
   $value=sqlcmd -S $SqlServer -E -C -I -d $Database -l 5 -h -1 -W -Q "SET NOCOUNT ON; SELECT COUNT(*) FROM TournamentOrders WHERE Id='$hid' AND CancelledAt IS NOT NULL AND CancellationState='expired';" -b
   if(($value -join '').Trim()-eq'1'){$done=$true;break};Start-Sleep -Seconds 4
  }
  Check $done 'server worker expires team without any customer order API call'
  Check ((Event $workerEvent.id).remaining-eq4) 'worker expiration returns reserved capacity'
 }
}finally{
 foreach($s in $script:staff){try{
  $current=(Need (Call GET '/api/owner/employees' $null $owner) @(200) 'cleanup staff lookup')|Where-Object id -eq $s.id
  if($current){$close=@{}+$s.body;$close.Remove('password');$close.active=$false;$close.revision=$current.revision;$null=Need (Call PUT "/api/owner/employees/$($s.id)" $close $owner) @(200) 'deactivate fixture employee'}
 }catch{Write-Host 'FAIL cleanup: fixture employee could not be deactivated';$script:failures+='staff cleanup'}}
 if($vid-and$owner){try{
  $current=(Need (Call GET '/api/owner/venues' $null $owner) @(200) 'cleanup venue lookup')|Where-Object id -eq $vid
  if($current){$close=@{}+$venueBody;$close.active=$false;$close.revision=$current.revision;$null=Need (Call PUT "/api/owner/venues/$vid" $close $owner) @(200) 'deactivate fixture venue'}
 }catch{Write-Host 'FAIL cleanup: fixture venue could not be deactivated';$script:failures+='fixture cleanup'}}
}
Write-Host "Completed $script:checks tournament assertions; $($script:failures.Count) failed. Fixture evidence retained in inactive venue."
if($script:failures.Count){throw 'Tournament regression failed; see labelled assertions above.'}
