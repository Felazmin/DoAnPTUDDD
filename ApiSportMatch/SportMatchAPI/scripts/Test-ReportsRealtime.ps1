param([string]$BaseUrl='http://127.0.0.1:5007',[string]$SqlServer='lpc:(local)',[string]$Database='SportMatchDb')
$ErrorActionPreference='Stop';$script:checks=0;$actors=@();$sockets=@();$requests=[Collections.Generic.List[string]]::new();$messageId=[guid]::NewGuid().ToString();$conversationRequest=[guid]::NewGuid().ToString();$venue='step9-'+[guid]::NewGuid().ToString('N');$b1=[guid]::NewGuid().ToString();$b2=[guid]::NewGuid().ToString();$se=[guid]::NewGuid().ToString();$so=[guid]::NewGuid().ToString();$te=[guid]::NewGuid().ToString();$tord=[guid]::NewGuid().ToString()
function Check($ok,$label){if(!$ok){throw "FAIL $label"};$script:checks++;Write-Output "PASS $label"}
function Sql($query){$out=sqlcmd -S $SqlServer -E -C -I -d $Database -h -1 -W -b -Q "SET NOCOUNT ON; $query";if($LASTEXITCODE-ne0){throw 'Step9 SQL fixture failed'};($out-join '').Trim()}
function Api($method,$path,$body=$null,$token=''){
 $p=@{Method=$method;Uri="$BaseUrl$path";SkipHttpErrorCheck=$true;TimeoutSec=40}
 if($token){$p.Headers=@{Authorization="Bearer $token"}}
 if($null-ne$body){$p.Body=$body|ConvertTo-Json -Depth 15 -Compress;$p.ContentType='application/json; charset=utf-8'}
 for($i=0;$i-lt4;$i++){$r=Invoke-WebRequest @p;if([int]$r.StatusCode-ne429){break};Start-Sleep -Seconds 22}
 $data=$null;if($r.Content){try{$data=$r.Content|ConvertFrom-Json}catch{}}
 @{Status=[int]$r.StatusCode;Data=$data}
}
function Good($result,$name){if($result.Status-notin@(200,201)){throw "$name HTTP $($result.Status); body withheld"};$result.Data}
function Login($identifier){(Good (Api POST '/api/auth/login' @{identifier=$identifier;password='Demo1234'}) 'login').accessToken}
function NewActor($suffix){
 $id=[guid]::NewGuid().ToString();$email="step9.$id@example.demo";$recovery=[Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(20))
 $null=Good (Api POST '/api/auth/register' @{requestId=$id;name="Kiểm thử trực tiếp $suffix";identifier=$email;password='Demo1234';recoveryCode=$recovery;consent=$true}) 'create actor'
 @{id=$id;token=(Login $email);closed=$false}
}
function Disable($actor){if(!$actor.closed){$me=Good (Api GET '/api/auth/me' $null $actor.token) 'actor revision';$null=Good (Api POST "/api/admin/users/$($actor.id)/status" @{requestId=[guid]::NewGuid().ToString();revision=$me.revision;active=$false;reason='Kết thúc tài khoản kiểm thử bước chín';password='Demo1234'} $admin) 'disable actor';$actor.closed=$true}}
function ReadPacket($state,$timeout=4000){
 $clock=[Diagnostics.Stopwatch]::StartNew()
 try{
  while($true){
   $index=$state.buffer.IndexOf([char]30)
   if($index-ge0){$packet=$state.buffer.Substring(0,$index);$state.buffer=$state.buffer.Substring($index+1);if($packet){return ($packet|ConvertFrom-Json)};continue}
   if(!$state.readTask){$state.bytes=[byte[]]::new(16384);$state.readTask=$state.socket.ReceiveAsync([ArraySegment[byte]]::new($state.bytes),[Threading.CancellationToken]::None)}
   $remaining=[int]($timeout-$clock.ElapsedMilliseconds);if($remaining-le0-or!$state.readTask.Wait($remaining)){return $null}
   $r=$state.readTask.GetAwaiter().GetResult();$state.readTask=$null
   if($r.MessageType-eq[Net.WebSockets.WebSocketMessageType]::Close){return $null}
   $state.buffer += [Text.Encoding]::UTF8.GetString($state.bytes,0,$r.Count)
  }
 }catch [OperationCanceledException]{return $null}catch [Net.WebSockets.WebSocketException]{return $null}
}
function OpenSocket($token){
 $ws=[Net.WebSockets.ClientWebSocket]::new();$ws.Options.SetRequestHeader('Authorization',"Bearer $token");$cts=[Threading.CancellationTokenSource]::new(8000)
 try{$uri=[uri]($BaseUrl.Replace('https:','wss:').Replace('http:','ws:')+'/hubs/updates');$null=$ws.ConnectAsync($uri,$cts.Token).GetAwaiter().GetResult();$bytes=[Text.Encoding]::UTF8.GetBytes('{"protocol":"json","version":1}'+[char]30);$null=$ws.SendAsync([ArraySegment[byte]]::new($bytes),[Net.WebSockets.WebSocketMessageType]::Text,$true,$cts.Token).GetAwaiter().GetResult();$state=@{socket=$ws;buffer=''};$handshake=ReadPacket $state; if($null-eq$handshake-or$handshake.error){throw 'SignalR handshake failed'};$state}finally{$cts.Dispose()}
}
function WaitHint($state,$scope,$baseline,$timeout=5000){
 $clock=[Diagnostics.Stopwatch]::StartNew()
 while($clock.ElapsedMilliseconds-lt$timeout){$packet=ReadPacket $state ([int]($timeout-$clock.ElapsedMilliseconds));if(!$packet){return $null};if($packet.type-eq1-and$packet.target-eq'Changed'-and$packet.arguments[0].scope-eq$scope-and$packet.arguments[0].sequence-gt$baseline){return $packet.arguments[0]}}
 $null
}
try{
 $admin=Login 'admin@nvh.demo';$owner=Login 'owner@nvh.demo';$outsider=Login 'other-owner@nvh.demo';$viewer=Login '0909000002'
 $ownerId=(Good (Api GET '/api/auth/me' $null $owner) 'owner').id
 $a=NewActor 'A';$actors+=,$a;$b=NewActor 'B';$actors+=,$b
 $aid=[guid]$a.id;$oid=[guid]$ownerId
 $null=Sql @"
INSERT Venues(Id,Name,OwnerId,OpenHour,CloseHour,Address,Sport,Phone,Active,HasPublished,AdminSuspended,ReviewState,ReviewNote,CancelThresholdHours,CancelMinimumHours,CancelEarlyPercent,CancelLatePercent)
VALUES('$venue',N'[Kiểm thử] Tổng hợp bước 9','$oid',6,22,N'TP.HCM',N'Cầu lông','0901234567',0,0,0,'draft','',2,0,95,50);
INSERT Courts(VenueId,Name,PricePerHour,Active) VALUES('$venue',N'Sân kiểm thử',120000,0);
DECLARE @court int=SCOPE_IDENTITY();
INSERT Bookings(Id,CustomerId,RequestId,CourtId,Date,StartHour,Hours,HourlyPrice,Total,ContactName,ContactPhone,CreatedAt,PaidAt,PaidBy,CancelledAt,CancellationState,RefundAmount,RefundedAt,RefundedBy,RefundMethod,RefundReference)
VALUES('$b1','$aid','$b1',@court,'2010-01-02',8,1,120000,120000,N'Khách kiểm thử','0901234567','2010-01-01T00:00:00+07:00','2010-01-01T17:00:00+00:00','$oid','2010-01-03T00:00:00+07:00','approved',60000,'2010-01-02T17:00:00+00:00','$oid','cash','step9'),
('$b2','$aid','$b2',@court,'2010-01-02',10,1,80000,80000,N'Khách kiểm thử','0901234567','2010-01-01T00:00:00+07:00','2010-01-03T01:00:00+07:00','$oid','2010-01-03T02:00:00+07:00','approved',30000,NULL,NULL,'','');
INSERT SocialEvents(Id,VenueId,Title,Description,Start,Minutes,Capacity,Price,Active,CreatedAt,CancelReason,CreateHash)
VALUES('$se','$venue',N'Social kiểm thử',N'Dữ liệu kiểm thử riêng','2010-01-02T09:00:00+07:00',60,10,50000,0,'2010-01-01T00:00:00+07:00','',REPLICATE('A',64));
INSERT SocialOrders(Id,EventId,CustomerId,Quantity,UnitPrice,Total,EventTitle,VenueName,VenueAddress,Start,Minutes,ContactName,ContactPhone,Note,CreatedAt,Deadline,PaymentState,PaidAt,PaidBy,CancellationState,CancelReason,ReviewNote,RefundAmount,RefundMethod,RefundReference,QrSecret,CreateHash)
VALUES('$so','$se','$aid',2,50000,90000,N'Social kiểm thử',N'Sân kiểm thử',N'TP.HCM','2010-01-02T09:00:00+07:00',60,N'Khách kiểm thử','0901234567','','2010-01-01T00:00:00+07:00','2010-01-01T00:15:00+07:00','paid','2010-01-02T01:00:00+07:00','$oid','none','','',0,'','',REPLICATE('B',64),REPLICATE('C',64));
INSERT TournamentEvents(Id,VenueId,Title,Description,Start,Minutes,Capacity,Price,Active,CreatedAt,CancelReason,CreateHash)
VALUES('$te','$venue',N'Giải kiểm thử',N'Dữ liệu kiểm thử riêng','2010-01-02T14:00:00+07:00',60,8,150000,0,'2010-01-01T00:00:00+07:00','',REPLICATE('D',64));
INSERT TournamentOrders(Id,EventId,CustomerId,TeamName,PartnerName,BirthYear,Email,SkillLevel,AcceptedTerms,Quantity,UnitPrice,Total,EventTitle,VenueName,VenueAddress,Start,Minutes,ContactName,ContactPhone,Note,CreatedAt,Deadline,PaymentState,PaidAt,PaidBy,CancellationState,CancelReason,ReviewNote,RefundAmount,RefundMethod,RefundReference,QrSecret,CreateHash)
VALUES('$tord','$te','$aid',N'Đội kiểm thử',N'Bạn kiểm thử',1998,'test@example.demo','3.5',1,1,150000,150000,N'Giải kiểm thử',N'Sân kiểm thử',N'TP.HCM','2010-01-02T14:00:00+07:00',60,N'Khách kiểm thử','0901234567','','2010-01-01T00:00:00+07:00','2010-01-01T00:15:00+07:00','paid','2010-01-02T02:00:00+07:00','$oid','none','','',0,'','',REPLICATE('E',64),REPLICATE('F',64));
"@
 $base="/api/reports/summary?from=2010-01-02&to=2010-01-03&venue=$venue"
 Check ((Api GET $base).Status-eq401) 'summary requires authentication'
 Check ((Api GET $base $null $a.token).Status-eq403) 'customer cannot access management report'
 Check ((Api GET $base $null $outsider).Status-in@(403,404)) 'other owner cannot inspect private venue report'
 Check ((Api GET $base $null $viewer).Status-eq403) 'employee without reports permission cannot inspect report'
 $r=Good (Api GET $base $null $owner) 'owner summary'
 Check ($r.collected-eq440000-and$r.refunded-eq60000-and$r.net-eq380000) 'all three sources reconcile actual receipt and refund once'
 Check ($r.pendingRefund-eq30000-and$r.pendingRefundCount-eq1) 'pending refund remains separate from actual net'
 Check ($r.totalOrders-eq4-and$r.cancelledOrders-eq2) 'service-date counts include current cancellation state'
 Check ($r.daily[0].collected-eq360000-and$r.daily[0].refunded-eq0) 'Vietnam midnight receipt belongs to first report day'
 Check ($r.daily[1].collected-eq80000-and$r.daily[1].refunded-eq60000) 'refund and receipt follow cash date instead of service date'
 Check (@($r.bySource).Count-eq3-and($r.bySource|Where-Object source -eq 'social').units-eq2) 'social seats remain distinct from order count'
 Check ($null-eq$r.system) 'owner report excludes admin global account statistics'
 Check (@($r.daily).Count-eq2-and$r.timeZone-eq'Asia/Ho_Chi_Minh') 'daily report has exact inclusive Vietnamese date interval'
 Check (($r|ConvertTo-Json -Depth 20)-notmatch'ContactPhone|password|RecoveryHash|QrSecret') 'summary contains no private contact or authentication fields'
 $ar=Good (Api GET $base $null $admin) 'admin report'
 Check ($ar.collected-eq$r.collected-and$ar.system.customers-ge2) 'admin reads same filtered money and real global counts'
 Check ($ar.csv-match'2010-01-02'-and$ar.csv-match'360000') 'CSV uses same report snapshot and exact numeric totals'
 Check ((Api GET "/api/reports/summary?from=2010-01-03&to=2010-01-02" $null $owner).Status-eq400) 'reversed report range rejected'
 Check ((Api GET "/api/reports/summary?from=2010-01-01&to=2011-01-01" $null $admin).Status-eq400) 'oversized report period rejected'
 $empty=Good (Api GET "/api/reports/summary?from=2010-01-04&to=2010-01-04&venue=$venue" $null $owner) 'empty interval'
 Check ($empty.totalOrders-eq0-and$empty.collected-eq0-and$empty.pendingRefund-eq30000) 'empty period has zero flow while outstanding refunds remain current'
 $sockA=OpenSocket $a.token;$sockets+=,$sockA;$sockB=OpenSocket $b.token;$sockets+=,$sockB;$sockOther=OpenSocket $outsider;$sockets+=,$sockOther
 Check ($sockA.socket.State-eq'Open'-and$sockB.socket.State-eq'Open') 'two authenticated SignalR WebSocket handshakes succeed'
 Check ((Api POST '/hubs/updates/negotiate?negotiateVersion=1').Status-eq401) 'anonymous SignalR negotiation rejected'
 $baseline=[long](Sql 'SELECT ISNULL(MAX(Id),0) FROM LiveChange;')
 $request=[guid]::NewGuid().ToString();$requests.Add($request)
 $null=Good (Api POST '/api/communication/favorites' @{requestId=$request;venueId='osm-way-112337549';favorite=$true} $a.token) 'private favorite write'
 $hint=WaitHint $sockA 'communication' $baseline
 Check ($null-ne$hint) 'committed private mutation pushes SignalR without waiting eight seconds'
 Check (@($hint.PSObject.Properties.Name).Count-eq2-and$hint.scope-eq'communication') 'wire hint contains only sequence and scope'
 Check ($null-eq(WaitHint $sockB 'communication' $baseline 1200)) 'another customer receives no private favorite hint'
 Check ($null-eq(WaitHint $sockOther 'communication' $baseline 1200)) 'unrelated owner receives no private favorite hint'
 $null=Good (Api POST '/api/communication/favorites' @{requestId=$request;venueId='osm-way-112337549';favorite=$true} $a.token) 'favorite replay'
 Check ((Good (Api GET '/api/communication/favorites' $null $a.token) 'favorite read').total-eq1) 'HTTP retry after push never duplicates favorite'
 $conversation=Good (Api POST '/api/communication/conversations' @{requestId=$conversationRequest;peerId=$b.id} $a.token) 'conversation'
 $baseline=[long](Sql 'SELECT ISNULL(MAX(Id),0) FROM LiveChange;')
 $null=Good (Api POST "/api/communication/conversations/$($conversation.id)/messages" @{requestId=$messageId;text='[Kiểm thử bước 9] Tin nhắn qua kết nối trực tiếp.';attachmentId=$null} $a.token) 'send live chat'
 Check ($null-ne(WaitHint $sockB 'communication' $baseline)) 'chat participant receives direct update hint'
 Check ($null-eq(WaitHint $sockOther 'communication' $baseline 1200)) 'nonparticipant receives no chat invalidation'
 Disable $b
 $clock=[Diagnostics.Stopwatch]::StartNew();while($sockB.socket.State-eq'Open'-and$clock.ElapsedMilliseconds-lt5000){$null=ReadPacket $sockB 2000}
 Check ($sockB.socket.State-ne'Open') 'blocking an account closes existing persistent connection'
 Check ((Api GET '/api/communication/favorites' $null $b.token).Status-eq401) 'revoked bearer cannot read REST after connection closes'
 Write-Output "Completed $script:checks reports and SignalR checks."
}finally{
 foreach($socket in $sockets){$socket.socket.Abort();$socket.socket.Dispose()}
 $null=Sql "DELETE FROM UserNotice WHERE EventKey='chat:$messageId'; DELETE FROM DirectMessage WHERE Id='$messageId'; DELETE FROM CommunicationAction WHERE Id IN ('$messageId','$conversationRequest'); DELETE FROM DirectConversation WHERE Id='$conversationRequest' AND NOT EXISTS(SELECT 1 FROM DirectMessage WHERE ConversationId='$conversationRequest'); DELETE FROM TournamentOrders WHERE Id='$tord'; DELETE FROM TournamentEvents WHERE Id='$te'; DELETE FROM SocialOrders WHERE Id='$so'; DELETE FROM SocialEvents WHERE Id='$se'; DELETE FROM Bookings WHERE Id IN ('$b1','$b2'); DELETE FROM Courts WHERE VenueId='$venue'; DELETE FROM Venues WHERE Id='$venue';"
 foreach($actor in $actors){Disable $actor}
}
