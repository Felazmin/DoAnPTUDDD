param([string]$BaseUrl='http://localhost:5006',[string]$SqlServer='lpc:(local)',[string]$Database='SportMatchDb')
$ErrorActionPreference='Stop'
function Call($method,$path,$body=$null,$token=''){
 $p=@{Method=$method;Uri="$BaseUrl$path";SkipHttpErrorCheck=$true;TimeoutSec=40}
 if($token){$p.Headers=@{Authorization="Bearer $token"}}
 if($null-ne$body){$p.Body=$body|ConvertTo-Json -Depth 12 -Compress;$p.ContentType='application/json; charset=utf-8'}
 for($i=0;$i-lt4;$i++){$r=Invoke-WebRequest @p;if([int]$r.StatusCode-ne429){break};Start-Sleep -Seconds 22}
 $data=$null;if($r.Content){try{$data=$r.Content|ConvertFrom-Json}catch{}}
 @{Status=[int]$r.StatusCode;Data=$data}
}
function Good($r,$name){if($r.Status-notin@(200,201)){throw "Walkthrough $name HTTP $($r.Status); body withheld"};$r.Data}
function Id($key){$bytes=[Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes("SportMatch:engagement-walkthrough:$key"));([guid]::new([byte[]]$bytes[0..15])).ToString()}
function Login($name){(Good (Call POST '/api/auth/login' @{identifier=$name;password='Demo1234'}) 'login').accessToken}
$owner=Login 'owner@nvh.demo';$customer=Login 'demo@nvh.vn';$other=Login 'minhphat@nvh.demo';$admin=Login 'admin@nvh.demo'
foreach($spec in @(
 @{key='hung';token=$customer;message='[Minh họa đồ án] Mình muốn tìm bạn chơi cầu lông cuối tuần tại TP.HCM. Các bạn thường chơi khung giờ nào?';},
 @{key='phat';token=$other;message='[Minh họa đồ án] Mình là Minh Phát, thích chơi cầu lông và giao lưu vào buổi sáng. Rất vui được làm quen cùng mọi người.';}
)){
 $pidemo=Id "post:$($spec.key)";$probe=Call GET "/api/engagement/posts/$pidemo" $null $spec.token
 if($probe.Status-eq404){$null=Good (Call POST '/api/engagement/posts' @{requestId=$pidemo;groupId='public';message=$spec.message} $spec.token) 'create demo post'}
 elseif($probe.Status-ne200){throw 'Cannot inspect existing demo post'}
}
$groupId=Id 'group:weekend';$groupName='Cầu lông SportMatch cuối tuần · Minh họa'
$groups=Good (Call GET "/api/engagement/groups?mine=true&search=$([uri]::EscapeDataString($groupName))" $null $owner) 'inspect demo group'
$g=$groups.items|Where-Object id -eq $groupId
if(!$g){
 $g=Good (Call POST '/api/engagement/groups' @{requestId=$groupId;name=$groupName;description='Nhóm minh họa dành cho người thích cầu lông tại TP.HCM; chủ nhóm xét duyệt thành viên trước khi đăng bài.';capacity=12;requiresApproval=$true} $owner) 'create demo group'
 $g=Good (Call POST "/api/engagement/admin/groups/$groupId/review" @{requestId=(Id 'group:approve');revision=$g.revision;state='approved';reason='Duyệt nhóm minh họa của đồ án SportMatch'} $admin) 'approve demo group'
 $null=Good (Call POST "/api/engagement/groups/$groupId/membership" @{requestId=(Id 'member:phat');revision=$g.revision;joined=$true} $other) 'pending demo member'
}
$vid='venue-e769580e99fd46ef9a316cde3ef93060'
$v=(Good (Call GET '/api/owner/venues' $null $owner) 'inspect demo venue')|Where-Object id -eq $vid
$bookings=@{}
if($v-and$v.active-and$v.hasPublished-and!$v.adminSuspended){
 $court=$v.courts|Where-Object active|Select-Object -First 1
 if($court){foreach($spec in @(@{key='hung';token=$customer;name='Nguyễn Văn Hùng';hour=10},@{key='phat';token=$other;name='Lê Minh Phát';hour=11})){
  $requestKey=Id "booking:$($spec.key)";$me=Good (Call GET '/api/auth/me' $null $spec.token) 'inspect demo actor';$actorKey=[guid]$me.id;$safeRequest=[guid]$requestKey
  $existing=sqlcmd -S $SqlServer -E -C -I -d $Database -l 5 -h -1 -W -Q "SET NOCOUNT ON; SELECT CONVERT(varchar(36),Id) FROM Bookings WHERE RequestId='$safeRequest' AND CustomerId='$actorKey';" -b
  if($LASTEXITCODE-ne0){throw 'Cannot inspect stable walkthrough booking request'}
  $existing=($existing -join '').Trim()
  if(!$existing){
   $date=[DateTimeOffset]::UtcNow.ToOffset([TimeSpan]::FromHours(7)).AddDays(26).ToString('yyyy-MM-dd')
   $b=Good (Call POST '/api/bookings' @{requestId=$requestKey;courtId=$court.id;date=$date;startHour=$spec.hour;hours=1;contactName=$spec.name;contactPhone='0901234567';expectedHourlyPrice=$court.pricePerHour} $spec.token) 'create dedicated review fixture'
  }else{$existing=[guid]$existing;$b=Good (Call GET "/api/bookings/$existing" $null $spec.token) 'inspect existing demo booking'}
  $bid=$b.id
  if($b.venueId-ne$vid-or$b.status-eq'cancelled'){Write-Output 'Existing changed or cancelled demo booking preserved.';continue}
  if(!$b.paid){$b=Good (Call POST "/api/bookings/$bid/onsite-payment" @{revision=$b.revision} $owner) 'record simulated demo receipt'}
  if($b.attendance-ne'completed'){
   # Deliberately isolated clock fixture, not a real booking or payment. Never change system time.
   $safe=[guid]$bid;$cid=[int]$court.id
   $query="SET NOCOUNT ON; SET QUOTED_IDENTIFIER ON; UPDATE b SET [Date]=CONVERT(date,DATEADD(day,-2,SWITCHOFFSET(SYSDATETIMEOFFSET(),'+07:00'))),Attendance='completed',AttendanceAt=SYSDATETIMEOFFSET() FROM Bookings b JOIN Courts c ON c.Id=b.CourtId WHERE b.Id='$safe' AND c.Id=$cid AND c.VenueId='$vid' AND b.CancelledAt IS NULL AND b.PaidAt IS NOT NULL; IF @@ROWCOUNT<>1 THROW 51010,'Unexpected demo fixture',1; DELETE FROM BookingSlots WHERE BookingId='$safe';"
   $null=sqlcmd -S $SqlServer -E -C -I -d $Database -l 5 -Q $query -b
   if($LASTEXITCODE-ne0){throw 'Review walkthrough time fixture failed'}
  }
  $bookings[$spec.key]=$bid
 }}
}else{Write-Output 'Tournament demo venue is unavailable; public posts/group kept, review clock fixtures skipped.'}
if($bookings.ContainsKey('phat')){
 $rid=Id 'review:phat'
 $mine=Good (Call GET '/api/engagement/own-reviews' $null $other) 'inspect own demo review'
 if(!($mine.items|Where-Object bookingId -eq $bookings.phat)){
  $null=Good (Call POST '/api/engagement/reviews' @{requestId=$rid;bookingId=$bookings.phat;stars=5;message='[Minh họa đồ án] Sân sạch sẽ, thông tin lịch đặt rõ ràng và nhân viên hỗ trợ chu đáo.'} $other) 'verified demo review'
 }
}
$ticketId=Id 'support:hung';$probe=Call GET "/api/engagement/tickets/$ticketId" $null $customer
if($probe.Status-eq404){
 $body=@{requestId=$ticketId;subject='Minh họa · Hỏi về lịch đặt và biên nhận';message='Đây là dữ liệu minh họa của đồ án. Tôi muốn được giải thích cách xem lịch đặt và biên nhận đã thanh toán.';referenceKind='none';referenceId=$null}
 if($bookings.ContainsKey('hung')){$body.referenceKind='booking';$body.referenceId=$bookings.hung}
 $ticket=Good (Call POST '/api/engagement/tickets' $body $customer) 'create demo support'
 $null=Good (Call POST "/api/engagement/tickets/$ticketId/messages" @{requestId=(Id 'support:reply');revision=$ticket.revision;message='[Minh họa] Admin đã tiếp nhận. Bạn mở lịch đặt tương ứng để xem trạng thái và biên nhận; yêu cầu hỗ trợ không tự tạo hoàn tiền.'} $admin) 'reply to demo support'
}elseif($probe.Status-ne200){throw 'Cannot inspect demo support ticket'}
Write-Output 'Walkthrough ready: two public posts, moderated group and private support sample. Existing changes and passwords preserved.'
if($bookings.ContainsKey('hung')){Write-Output 'A completed demo booking is ready for Nguyen Van Hung to submit a review; Le Minh Phat has one example review.'}
