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
 $owner=Login 'owner@nvh.demo';$other=Login 'other-owner@nvh.demo';$customer=Login 'demo@nvh.vn';$second=Login 'minhphat@nvh.demo';$admin=Login 'admin@nvh.demo'
 $venueBody=@{requestId=[guid]::NewGuid().ToString();name='Tournament regression isolated venue';address='Isolated integration fixtures TP HCM';sport='Cầu lông';phone='0901234567';openHour=0;closeHour=24;active=$true}
 $v=Need (Call POST '/api/owner/venues' $venueBody $owner) @(200,201) 'create venue';$vid=$v.id
 for($i=1;$i-le7;$i++){$v=Need (Call POST "/api/owner/venues/$vid/courts" @{name="Regression court $i";pricePerHour=120000;active=$true} $owner) @(200) 'create court'}
 $courts=@($v.courts|Sort-Object id|ForEach-Object id)
 Approve-TestVenue $BaseUrl $owner $vid
 $scheduler=Employee @('schedule');$noSchedule=Employee @()
 $eb=EventBody $courts[0] 7 2;$e=CreateEvent $eb
 Check ((Call POST '/api/tournaments/events' $eb).Status-eq401) 'anonymous cannot create tournament'
 Check ((Call POST '/api/tournaments/events' $eb $customer).Status-eq403) 'customer cannot create tournament'
 Check ((Call POST '/api/tournaments/events' $eb $other).Status-eq404) 'foreign owner cannot allocate venue'
 Check ((Call POST '/api/tournaments/events' $eb $owner).Status-eq200) 'event same request replays'
 $changed=@{}+$eb;$changed.title='Changed tournament title'
 Check ((Call POST '/api/tournaments/events' $changed $owner).Status-eq409) 'changed event replay conflicts'
 foreach($stamp in @('0001-01-01T00:00:00+00:00','9999-12-31T23:00:00+00:00')){
  $bad=EventBody $courts[1];$bad.start=$stamp
  Check ((Call POST '/api/tournaments/events' $bad $owner).Status-eq400) 'extreme event timestamp rejected without server overflow'
 }
 foreach($patch in @(@{capacity=0},@{capacity=33},@{minutes=0},@{minutes=29},@{minutes=45},@{minutes=241})){
  $bad=EventBody $courts[1];foreach($k in $patch.Keys){$bad[$k]=$patch[$k]}
  Check ((Call POST '/api/tournaments/events' $bad $owner).Status-eq400) "event boundary rejected: $($patch.Keys -join ',')=$($patch.Values -join ',')"
 }
 foreach($boundary in @(@{capacity=1;minutes=30;day=10},@{capacity=32;minutes=240;day=11})){
  $b=EventBody $courts[1] $boundary.day $boundary.capacity;$b.minutes=$boundary.minutes
  $r=Call POST '/api/tournaments/events' $b $owner
  Check ($r.Status-in200,201) "valid event boundary capacity=$($boundary.capacity) minutes=$($boundary.minutes)"
 }
 foreach($query in @('from=0001-01-01','from=9999-12-31','from=2026-12-10&to=2026-12-01','from=2026-12-01&to=2027-02-01','from=invalid')){
  Check ((Call GET "/api/tournaments/events?$query").Status-eq400) "invalid event date range rejected: $query"
 }
 $bb=BuyBody $e;$o=Need (Call POST '/api/tournaments/orders' $bb $customer) @(201) 'register team'
 Check ([DateTimeOffset]$o.deadline-le[DateTimeOffset]$e.start) 'registration hold deadline never exceeds event start'
 $replay=Call POST '/api/tournaments/orders' $bb $customer
 Check ($replay.Status-eq200-and$replay.Data.id-eq$o.id-and(Event $e.id).remaining-eq1) 'registration replay retains one slot and id'
 $changed=@{}+$bb;$changed.teamName='Changed Team'
 Check ((Call POST '/api/tournaments/orders' $changed $customer).Status-eq409) 'changed registration replay conflicts'
 Check ((Call POST '/api/tournaments/orders' (BuyBody $e) $customer).Status-eq409) 'new request cannot duplicate active customer registration'
 Check ((Call POST '/api/tournaments/orders' $bb $second).Status-eq404) 'request id cannot replay another customer registration'
 Check ((Call GET "/api/tournaments/orders/$($o.id)").Status-eq401) 'anonymous cannot read private registration'
 foreach($actor in @($second,$other)){Check ((Call GET "/api/tournaments/orders/$($o.id)" $null $actor).Status-eq404) 'foreign actor cannot read private registration'}
 Check ((Action $o 'cancellation' $second).Status-eq404) 'foreign customer cannot mutate another registration'
 Privacy (Event $e.id) 'public event detail exposes no private buyer fields'
 foreach($view in @('matches','results','standings')){
  $r=Call GET "/api/tournaments/events/$($e.id)/$view" $null $customer
  Check ($r.Status-eq200) "participant can read $view";Privacy $r.Data "$view contains no buyer secrets or contact fields"
  if($view-eq'matches'){
   $teamJson=ConvertTo-Json -InputObject $r.Data.teams -Depth 10 -Compress
   Check ($teamJson-notmatch '(?i)"(?:partnerName|checkedInAt|paymentState)"\s*:') 'participant team lookup excludes partner and payment/attendance metadata'
  }
  Check ((Call GET "/api/tournaments/events/$($e.id)/$view").Status-eq401) "anonymous cannot read $view"
  Check ((Call GET "/api/tournaments/events/$($e.id)/$view" $null $second).Status-in@(403,404)) "outsider cannot read $view"
  Check ((Call GET "/api/tournaments/events/$($e.id)/$view" $null $other).Status-in@(403,404)) "foreign owner cannot read $view"
  Check ((Call GET "/api/tournaments/events/$($e.id)/$view" $null $noSchedule).Status-in@(403,404)) "employee without schedule permission cannot read $view"
 }
 $bad=BuyBody $e;$bad.quantity=2
 Check ((Call POST '/api/tournaments/orders' $bad $second).Status-eq400) 'registration quantity must be one team'
 foreach($patch in @(@{birthYear=2100},@{email='invalid'},@{acceptedTerms=$false},@{consent=$false},@{skillLevel='9.0'})){
  $bad=BuyBody $e;foreach($k in $patch.Keys){$bad[$k]=$patch[$k]}
  Check ((Call POST '/api/tournaments/orders' $bad $second).Status-eq400) "invalid registration field rejected: $($patch.Keys -join ',')"
 }
 $null=Need (Call POST '/api/tournaments/orders' (BuyBody $e) $second) @(201) 'fill remaining team slot'
 Check ((Event $e.id).remaining-eq0) 'two independent customers occupy exactly capacity two'
 $smaller=@{}+$eb;$smaller.capacity=1;$smaller.revision=(Event $e.id).revision
 Check ((Call PUT "/api/tournaments/events/$($e.id)" $smaller $owner).Status-eq409) 'cannot shrink capacity below reserved teams'
 $race=CreateEvent (EventBody $courts[1] 7 1)
 $codes=Race @(@{path='/api/tournaments/orders';token=$customer;body=(BuyBody $race)},@{path='/api/tournaments/orders';token=$second;body=(BuyBody $race)})
 Check (@($codes|Where-Object{$_-eq201}).Count-eq1-and@($codes|Where-Object{$_-eq409}).Count-eq1-and(Event $race.id).remaining-eq0) 'last capacity race has exactly one winner'
 $same=CreateEvent (EventBody $courts[2] 7 2);$sb=BuyBody $same
 $codes=Race @(@{path='/api/tournaments/orders';token=$customer;body=$sb},@{path='/api/tournaments/orders';token=$customer;body=$sb})
 Check (@($codes|Where-Object{$_-eq201}).Count-eq1-and@($codes|Where-Object{$_-eq200}).Count-eq1-and(Event $same.id).remaining-eq1) 'concurrent identical registration creates exactly one hold'
 $duplicate=CreateEvent (EventBody $courts[2] 9 4)
 $codes=Race @(@{path='/api/tournaments/orders';token=$customer;body=(BuyBody $duplicate)},@{path='/api/tournaments/orders';token=$customer;body=(BuyBody $duplicate)})
 Check (@($codes|Where-Object{$_-eq201}).Count-eq1-and@($codes|Where-Object{$_-eq409}).Count-eq1-and(Event $duplicate.id).remaining-eq3) 'same customer different request race creates one active team'
 $date=$today.AddDays(7).ToString('yyyy-MM-dd')
 $booking=@{requestId=[guid]::NewGuid().ToString();courtId=$courts[0];date=$date;startHour=9;hours=1;contactName='Regression Buyer';contactPhone='0901234567';expectedHourlyPrice=120000}
 Check ((Call POST '/api/bookings' $booking $customer).Status-eq409) 'tournament CourtBlocks prevent normal booking'
 $social=EventBody $courts[0];$social.capacity=4
 Check ((Call POST '/api/social/events' $social $owner).Status-eq409) 'tournament prevents social allocation on same court'
 $social=EventBody $courts[3];$social.capacity=4
 $null=Need (Call POST '/api/social/events' $social $owner) @(200) 'social fixture'
 Check ((Call POST '/api/tournaments/events' (EventBody $courts[3]) $owner).Status-eq409) 'social CourtBlocks prevent tournament allocation'
 $booking.courtId=$courts[4];$booking.requestId=[guid]::NewGuid().ToString()
 $null=Need (Call POST '/api/bookings' $booking $customer) @(201) 'booking fixture'
 Check ((Call POST '/api/tournaments/events' (EventBody $courts[4]) $owner).Status-eq409) 'booking slots prevent tournament allocation'
 $tb=EventBody $courts[5];$sb=EventBody $courts[5];$sb.capacity=4
 $codes=Race @(@{path='/api/tournaments/events';token=$owner;body=$tb},@{path='/api/social/events';token=$owner;body=$sb})
 Check (@($codes|Where-Object{$_-in200,201}).Count-eq1-and@($codes|Where-Object{$_-eq409}).Count-eq1) 'social versus tournament concurrent allocation has one winner'
 $tb=EventBody $courts[6];$booking.courtId=$courts[6];$booking.requestId=[guid]::NewGuid().ToString()
 $codes=Race @(@{path='/api/tournaments/events';token=$owner;body=$tb},@{path='/api/bookings';token=$customer;body=$booking})
 Check (@($codes|Where-Object{$_-in200,201}).Count-eq1-and@($codes|Where-Object{$_-eq409}).Count-eq1) 'booking versus tournament concurrent allocation has one winner'
 $block=((Need (Call GET '/api/owner/venues' $null $owner) @(200) 'read blocks')|Where-Object id -eq $vid).blocks|Where-Object courtId -eq $courts[0]|Select-Object -First 1
 Check ($null-ne$block) 'tournament creates shared CourtBlocks'
 Check ((Call DELETE "/api/owner/venues/$vid/blocks/$($block.id)?revision=$([uri]::EscapeDataString($block.revision))" $null $owner).Status-eq409) 'owner cannot delete tournament block directly'
 $pause=@{}+$eb;$pause.active=$false;$pause.revision=(Event $e.id).revision
 $null=Need (Call PUT "/api/tournaments/events/$($e.id)" $pause $owner) @(200) 'pause tournament sales'
 $booking.courtId=$courts[0];$booking.requestId=[guid]::NewGuid().ToString()
 Check ((Call POST '/api/bookings' $booking $customer).Status-eq409) 'stopping sales retains tournament court blocks'
 $ce=Event $e.id
 $cancel=@{requestId=[guid]::NewGuid().ToString();revision=$ce.revision;note='Cancel isolated regression tournament'}
 $null=Need (Call POST "/api/tournaments/events/$($e.id)/cancel" $cancel $owner) @(200) 'cancel tournament'
 Check ((Call GET "/api/tournaments/events/$($e.id)" $null $customer).Status-eq200) 'registered customer retains cancelled event history access'
 Check ((Call GET "/api/tournaments/events/$($e.id)").Status-eq404) 'cancelled event history is hidden from anonymous users'
 $availability=Need (Call GET "/api/venues/$vid/availability?date=$date") @(200) 'availability after cancellation'
 Check ((($availability.courts|Where-Object id -eq $courts[0]).slots|Where-Object hour -eq 9).available) 'cancellation releases tournament court blocks'
 $replay=Call POST '/api/tournaments/orders' $bb $customer
 Check ($replay.Status-eq200-and$replay.Data.cancelled) 'registration replay after cancellation never revives team'
 $paidEvent=CreateEvent (EventBody $courts[0] 8 4)
 $p1=Paid $paidEvent;$p2=Paid $paidEvent $second
 foreach($actor in @('',$second,$other,$scheduler)){
  $code=(Call GET "/api/tournaments/proofs/$($p1.currentProofId)" $null $actor).Status
  Check ($code-eq$(if($actor){404}else{401})) 'proof isolated from anonymous and unauthorized actors'
 }
 $mb=@{requestId=[guid]::NewGuid().ToString();first=$p1.id;second=$p2.id;start=$paidEvent.start;courtId=$courts[0]}
 foreach($stamp in @('0001-01-01T00:00:00+00:00','9999-12-31T23:00:00+00:00')){
  $bad=@{}+$mb;$bad.start=$stamp
  Check ((Call POST "/api/tournaments/events/$($paidEvent.id)/matches" $bad $owner).Status-eq400) 'extreme match date rejected before arithmetic'
 }
 $m=Need (Call POST "/api/tournaments/events/$($paidEvent.id)/matches" $mb $owner) @(200,201) 'schedule match'
 $views=Need (Call GET "/api/tournaments/events/$($paidEvent.id)/matches" $null $scheduler) @(200) 'scoped scheduler can read matches'
 Privacy $views 'scheduler match and team lookup contains no private buyer data'
 Check ((Call POST "/api/tournaments/events/$($paidEvent.id)/matches" $mb $noSchedule).Status-in@(403,404)) 'employee without schedule permission cannot schedule'
 $own=Need (Call GET "/api/tournaments/events/$($paidEvent.id)/matches?mine=true" $null $customer) @(200) 'own match list'
 Check (@($own.items|Where-Object{$_.first-ne$p1.id-and$_.second-ne$p1.id}).Count-eq0-and@($own.items).Count-eq1) 'mine=true returns only customer team fixtures'
 Check ((Call POST "/api/tournaments/events/$($paidEvent.id)/matches" $mb $owner).Status-eq200) 'match create replays idempotently'
 $overlap=@{}+$mb;$overlap.requestId=[guid]::NewGuid().ToString()
 Check ((Call POST "/api/tournaments/events/$($paidEvent.id)/matches" $overlap $owner).Status-eq409) 'overlapping court or team match rejected'
 Check ((MatchAction $m 'result' $owner @{firstScore=21;secondScore=10}).Status-eq409) 'cannot record result before end and attendance'
 foreach($actor in @($owner,$customer,$other,$scheduler)){
  Check ((MatchAction $m 'correct-result' $actor @{firstScore=10;secondScore=21}).Status-eq403) 'non-admin cannot correct result'
 }
 if($TimeFixture){
  $near=CreateEvent (EventBody $courts[1] 12 4);$nearId=[guid]$near.id
  Sql "UPDATE TournamentEvents SET Start=DATEADD(minute,5,SYSDATETIMEOFFSET()) WHERE Id='$nearId';"
  $nb=BuyBody $near;$held=Need (Call POST '/api/tournaments/orders' $nb $customer) @(201) 'near-start hold'
  $near=Event $near.id
  Check ([DateTimeOffset]$held.deadline-eq[DateTimeOffset]$near.start) 'near-start registration deadline equals start, not event end'
  Sql "UPDATE TournamentEvents SET Start=DATEADD(minute,-1,SYSDATETIMEOFFSET()) WHERE Id='$nearId';"
  Check ((Call POST '/api/tournaments/orders' (BuyBody $near) $second).Status-eq409) 'registration is closed after start even while tournament continues'
  $heldId=[guid]$held.id
  Sql "UPDATE TournamentOrders SET Deadline=DATEADD(minute,-1,SYSDATETIMEOFFSET()) WHERE Id='$heldId';"
  $expired=Order $held.id
  Check ($expired.cancelled-and$expired.expired) 'expired unpaid team is cancelled and releases capacity'
  $retried=Call POST '/api/tournaments/orders' $nb $customer
  Check ($retried.Status-eq200-and$retried.Data.cancelled) 'expired request replay never renews its hold'
  $mid=[guid]$m.id;$id1=[guid]$p1.id;$id2=[guid]$p2.id
  Sql "UPDATE TournamentOrders SET CheckedInAt=SYSDATETIMEOFFSET() WHERE Id IN ('$id1','$id2'); UPDATE TournamentMatches SET Start=DATEADD(minute,-60,SYSDATETIMEOFFSET()) WHERE Id='$mid';"
  $views=Need (Call GET "/api/tournaments/events/$($paidEvent.id)/matches" $null $owner) @(200) 'read time fixture';$m=$views.items|Where-Object id -eq $mid
  $finished=Need (MatchAction $m 'result' $owner @{firstScore=21;secondScore=10}) @(200) 'record ended result'
  $rows=Need (Call GET "/api/tournaments/events/$($paidEvent.id)/standings" $null $customer) @(200) 'standings before correction'
  $row=$rows|Where-Object ticketId -eq $p1.id
  Check ($row.played-eq1-and$row.wins-eq1-and$row.scored-eq21-and$row.conceded-eq10) 'standings aggregate completed scores'
  Check ((MatchAction $finished 'correct-result' $admin @{firstScore=21;secondScore=21}).Status-eq400) 'admin correction cannot create tied result'
  $correction=@{requestId=[guid]::NewGuid().ToString();revision=$finished.revision;firstScore=10;secondScore=21;note='Correct isolated regression result'}
  $corrected=Need (Call POST "/api/tournaments/matches/$($finished.id)/correct-result" $correction $admin) @(200) 'admin correction'
  Check ($corrected.revision-ne$finished.revision) 'correction advances revision'
  $replayed=Call POST "/api/tournaments/matches/$($finished.id)/correct-result" $correction $admin
  Check ($replayed.Status-eq200-and$replayed.Data.revision-eq$corrected.revision) 'same correction request replays without another update'
  $wrong=@{}+$correction;$wrong.firstScore=11
  Check ((Call POST "/api/tournaments/matches/$($finished.id)/correct-result" $wrong $admin).Status-eq409) 'changed correction request replay conflicts'
  Check ((MatchAction $finished 'correct-result' $admin @{firstScore=11;secondScore=21}).Status-eq409) 'stale correction rejected'
  $rows=Need (Call GET "/api/tournaments/events/$($paidEvent.id)/standings" $null $customer) @(200) 'standings after correction'
  $row=$rows|Where-Object ticketId -eq $p1.id
  Check ($row.played-eq1-and$row.wins-eq0-and$row.losses-eq1-and$row.scored-eq10-and$row.conceded-eq21) 'standings recompute corrected result without double counting'
  Privacy $rows 'corrected standings remain private-data free'
 }else{Write-Host 'SKIP ended-result and correction assertions: use -TimeFixture for isolated SQL timestamp fixtures.'}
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
