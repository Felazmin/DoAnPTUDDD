param([string]$BaseUrl='http://localhost:5006',[string]$SqlServer='lpc:(local)',[string]$Database='SportMatchDb')
$ErrorActionPreference='Stop';$script:checks=0;$script:failed=@();$posts=@();$groupId=$null;$fixtureGroups=@();$vid=$null;$ticket=$null
. (Join-Path $PSScriptRoot 'Approve-TestVenue.ps1')
function Call($method,$path,$body=$null,$token=''){
 $p=@{Method=$method;Uri="$BaseUrl$path";SkipHttpErrorCheck=$true;TimeoutSec=40}
 if($token){$p.Headers=@{Authorization="Bearer $token"}}
 if($null-ne$body){$p.Body=$body|ConvertTo-Json -Depth 12 -Compress;$p.ContentType='application/json; charset=utf-8'}
 for($i=0;$i-lt4;$i++){$r=Invoke-WebRequest @p;if([int]$r.StatusCode-ne429){break};Start-Sleep -Seconds 22}
 $data=$null;if($r.Content){try{$data=$r.Content|ConvertFrom-Json}catch{}}
 @{Status=[int]$r.StatusCode;Data=$data}
}
function Need($r,$label){if($r.Status-notin@(200,201)){throw "$label HTTP $($r.Status), body withheld"};$r.Data}
function Check($ok,$label){$script:checks++;if($ok){Write-Host "PASS $label"}else{$script:failed+=$label;Write-Host "FAIL $label"}}
function Login($id){(Need (Call POST '/api/auth/login' @{identifier=$id;password='Demo1234'}) 'login').accessToken}
function Privacy($data,$label){$json=$data|ConvertTo-Json -Depth 15 -Compress;Check ($json-notmatch '(?i)"(?:authorId|ownerId|customerId|email|phone|contactPhone|contactName|identifier|passwordHash|securityVersion)"\s*:') $label}
function Ticket($id,$token=$customer){Need (Call GET "/api/engagement/tickets/$id" $null $token) 'read support ticket'}
function FixtureGroup($id){$r=Need (Call GET '/api/engagement/admin/groups?page=1&search=Isolation' $null $admin) 'read admin groups';$r.items|Where-Object id -eq $id}
try{
 $owner=Login 'owner@nvh.demo';$customer=Login 'demo@nvh.vn';$other=Login 'minhphat@nvh.demo';$admin=Login 'admin@nvh.demo';$employee=Login '0909000001'
 $suffix=[guid]::NewGuid().ToString('N').Substring(0,8)
 $gb=@{requestId=[guid]::NewGuid().ToString();name="Isolation Cầu lông $suffix";description='Nhóm kiểm thử quyền thành viên và kiểm duyệt cộng đồng.';capacity=2}
 $group=Need (Call POST '/api/engagement/groups' $gb $customer) 'create group';$groupId=$group.id;$fixtureGroups+=,$groupId
 Check ($group.state-eq'pending') 'new community group awaits admin review'
 Check ((Call POST "/api/engagement/admin/groups/$groupId/review" @{requestId=[guid]::NewGuid().ToString();revision=$group.revision;state='approved';reason='Kiểm thử không được tự duyệt'} $customer).Status-eq403) 'group creator cannot self-approve'
 $group=Need (Call POST "/api/engagement/admin/groups/$groupId/review" @{requestId=[guid]::NewGuid().ToString();revision=$group.revision;state='approved';reason='Duyệt nhóm kiểm thử riêng biệt'} $admin) 'approve group'
 $groups=Need (Call GET '/api/engagement/groups?search=cau%20long&page=1' $null $customer) 'accent insensitive group search'
 Check (@($groups.items|Where-Object id -eq $groupId).Count-eq1) 'Vietnamese group search works without accents'
 Privacy $groups 'public group lookup contains no user contact fields'
 $join=@{requestId=[guid]::NewGuid().ToString();revision=$group.revision;joined=$true}
 $joined=Need (Call POST "/api/engagement/groups/$groupId/membership" $join $other) 'join group'
 Check ($joined.joined-and$joined.members-eq2) 'second member occupies final group slot'
 Check ((Call POST "/api/engagement/groups/$groupId/membership" $join $other).Status-eq200) 'membership replay returns previous successful action'
 $full=Call POST "/api/engagement/groups/$groupId/membership" @{requestId=[guid]::NewGuid().ToString();revision=$joined.revision;joined=$true} $owner
 Check ($full.Status-eq409) 'full group cannot admit a third member'
 $pb=@{requestId=[guid]::NewGuid().ToString();groupId=$groupId;message="[Kiểm thử $suffix] Hẹn nhau chơi cầu lông vào cuối tuần."}
 $post=Need (Call POST '/api/engagement/posts' $pb $other) 'member posts';$posts+=,$post.id
 Check ((Call PUT "/api/engagement/posts/$($post.id)" @{requestId=[guid]::NewGuid().ToString();groupId=$groupId;revision=$post.revision;message='Người khác sửa bài viết không được phép.'} $customer).Status-in@(403,404)) 'group owner cannot edit another member post'
 Check ((Call POST "/api/engagement/posts/$($post.id)/delete" @{requestId=[guid]::NewGuid().ToString();revision=$post.revision} $customer).Status-in@(403,404)) 'group owner cannot delete another member post'
 $mod=@{requestId=[guid]::NewGuid().ToString();revision=$post.revision;hidden=$true;reason='Ẩn bài kiểm thử để đối chiếu quyền'}
 $hidden=Need (Call POST "/api/engagement/admin/posts/$($post.id)/moderate" $mod $admin) 'hide post'
 $edit=@{requestId=[guid]::NewGuid().ToString();groupId=$groupId;revision=$hidden.revision;message='[Kiểm thử] Nội dung được tác giả sửa, vẫn phải bị ẩn.'}
 $edited=Need (Call PUT "/api/engagement/posts/$($post.id)" $edit $other) 'edit hidden own post'
 Check $edited.hidden 'editing hidden post never bypasses admin moderation'
 $visible=Need (Call GET "/api/engagement/posts?group=$groupId&page=1" $null $customer) 'read visible group feed'
 Check (@($visible.items|Where-Object id -eq $post.id).Count-eq0) 'hidden post is absent from public group feed'
 Privacy $visible 'public post feed contains no contact or login fields'
 $current=FixtureGroup $groupId
 $left=Need (Call POST "/api/engagement/groups/$groupId/membership" @{requestId=[guid]::NewGuid().ToString();revision=$current.revision;joined=$false} $other) 'leave group'
 Check (!$left.joined) 'member can leave group'
 Check ((Call POST '/api/engagement/posts' @{requestId=[guid]::NewGuid().ToString();groupId=$groupId;message='Người đã rời nhóm không được đăng bài.'} $other).Status-in@(403,404,409)) 'non-member cannot post after leaving'
 $current=FixtureGroup $groupId
 $suspended=Need (Call POST "/api/engagement/admin/groups/$groupId/review" @{requestId=[guid]::NewGuid().ToString();revision=$current.revision;state='suspended';reason='Ngừng nhóm kiểm thử sau khi hoàn tất'} $admin) 'suspend fixture group'
 Check ((Call POST '/api/engagement/posts' @{requestId=[guid]::NewGuid().ToString();groupId=$groupId;message='Không đăng được bài vào nhóm đã tạm dừng.'} $customer).Status-in@(403,404,409)) 'suspended group prevents new posts'

 $gb2=@{requestId=[guid]::NewGuid().ToString();name="Isolation Duyệt thành viên $suffix";description='Nhóm kiểm thử yêu cầu xét duyệt thành viên trước khi đăng bài.';capacity=2;requiresApproval=$true}
 $g2=Need (Call POST '/api/engagement/groups' $gb2 $customer) 'create approval group';$fixtureGroups+=,$g2.id
 $g2=Need (Call POST "/api/engagement/admin/groups/$($g2.id)/review" @{requestId=[guid]::NewGuid().ToString();revision=$g2.revision;state='approved';reason='Duyệt nhóm kiểm thử yêu cầu thành viên'} $admin) 'approve second group'
 $pending=Need (Call POST "/api/engagement/groups/$($g2.id)/membership" @{requestId=[guid]::NewGuid().ToString();revision=$g2.revision;joined=$true} $other) 'request moderated membership'
 Check (!$pending.joined-and$pending.membershipState-eq'pending'-and$pending.members-eq1) 'membership request does not admit or reserve approved seat'
 Check ((Call POST '/api/engagement/posts' @{requestId=[guid]::NewGuid().ToString();groupId=$g2.id;message='Thành viên đang chờ không được phép đăng bài.'} $other).Status-in@(403,404,409)) 'pending member cannot post before owner review'
 Check ((Call GET "/api/engagement/groups/$($g2.id)/members?state=pending" $null $other).Status-in@(403,404)) 'pending member cannot read owner membership queue'
 $queue=Need (Call GET "/api/engagement/groups/$($g2.id)/members?state=pending" $null $customer) 'owner membership queue'
 Privacy $queue 'membership queue omits login and contact fields'
 $member=$queue.items|Select-Object -First 1
 $accepted=Need (Call POST "/api/engagement/groups/$($g2.id)/members/$($member.id)/review" @{requestId=[guid]::NewGuid().ToString();revision=$member.revision;approve=$true;note='Chấp nhận thành viên trong lượt kiểm thử'} $customer) 'approve member'
 Check ($accepted.member.state-eq'approved'-and$accepted.group.members-eq2) 'owner approval admits member within group capacity'
 $removed=Need (Call POST "/api/engagement/groups/$($g2.id)/members/$($member.id)/remove" @{requestId=[guid]::NewGuid().ToString();revision=$accepted.member.revision;note='Loại thành viên sau lượt kiểm thử riêng'} $customer) 'remove member'
 Check ($removed.member.state-eq'none'-and$removed.group.members-eq1) 'owner removal returns approved member slot'
 Check ((Call POST '/api/engagement/posts' @{requestId=[guid]::NewGuid().ToString();groupId=$g2.id;message='Thành viên đã bị loại không được đăng bài.'} $other).Status-in@(403,404,409)) 'removed member cannot retain posting permission'

 $venueBody=@{requestId=[guid]::NewGuid().ToString();name="[Kiểm thử] Engagement Isolation $suffix";address='Cơ sở riêng cho kiểm thử đánh giá và hỗ trợ';sport='Cầu lông';phone='0901234567';openHour=0;closeHour=24;active=$true}
 $v=Need (Call POST '/api/owner/venues' $venueBody $owner) 'create fixture venue';$vid=$v.id
 $v=Need (Call POST "/api/owner/venues/$vid/courts" @{name='Sân kiểm thử riêng';pricePerHour=120000;active=$true} $owner) 'create fixture court';$court=$v.courts[0].id
 Approve-TestVenue $BaseUrl $owner $vid
 $bb=@{requestId=[guid]::NewGuid().ToString();courtId=$court;date=[DateTimeOffset]::UtcNow.ToOffset([TimeSpan]::FromHours(7)).AddDays(5).ToString('yyyy-MM-dd');startHour=10;hours=1;contactName='Khách kiểm thử đánh giá';contactPhone='0901234567';expectedHourlyPrice=120000}
 $booking=Need (Call POST '/api/bookings' $bb $customer) 'create review fixture'
 $review=@{requestId=[guid]::NewGuid().ToString();bookingId=$booking.id;stars=5;message='Sân sạch sẽ, thông tin rõ ràng và nhân viên phục vụ chu đáo.'}
 Check ((Call POST '/api/engagement/reviews' $review $customer).Status-in@(400,409)) 'unpaid uncompleted booking cannot produce verified review'
 Check ((Call POST '/api/engagement/reviews' $review $other).Status-eq404) 'customer cannot review another customer booking'
 $paid=Need (Call POST "/api/bookings/$($booking.id)/onsite-payment" @{revision=$booking.revision} $owner) 'confirm fixture receipt'
 $bid=[guid]$booking.id
 $query="SET NOCOUNT ON; UPDATE Bookings SET Date=CONVERT(date,DATEADD(day,-1,SWITCHOFFSET(SYSDATETIMEOFFSET(),'+07:00'))),Attendance='completed',AttendanceAt=SYSDATETIMEOFFSET() WHERE Id='$bid';"
 $sqlOut=sqlcmd -S $SqlServer -E -C -I -d $Database -l 5 -Q $query -b 2>&1
 if($LASTEXITCODE-ne0){throw 'Isolated review time fixture SQL failed'}
 $rated=Need (Call POST '/api/engagement/reviews' $review $customer) 'submit verified review'
 $rr=Need (Call GET "/api/engagement/reviews?venue=$vid&page=1") 'read public review'
 Check ($rr.count-eq1-and[double]$rr.average-eq5) 'completed paid review contributes to public score'
 $published=(Need (Call GET '/api/venues') 'public venues')|Where-Object id -eq $vid
 Check ($published.reviewCount-eq1-and[double]$published.rating-eq5) 'venue discovery exposes current verified review score'
 Privacy $rr 'public review omits account contact and identity fields'
 Check (($rr|ConvertTo-Json -Depth 10)-notmatch [regex]::Escape($booking.id)) 'anonymous review does not expose private booking id'
 $hidden=Need (Call POST "/api/engagement/admin/reviews/$($rated.id)/moderate" @{requestId=[guid]::NewGuid().ToString();revision=$rated.revision;hidden=$true;reason='Kiểm thử điểm đánh giá sau khi ẩn'} $admin) 'hide verified review'
 $rr=Need (Call GET "/api/engagement/reviews?venue=$vid&page=1") 'public score after hide'
 Check ($rr.count-eq0-and@($rr.items).Count-eq0) 'hidden review is removed from both public count and average set'
 $published=(Need (Call GET '/api/venues') 'public venue score after hide')|Where-Object id -eq $vid
 Check ($published.reviewCount-eq0-and(!$published.rating-or[double]$published.rating-eq0)) 'venue discovery excludes hidden review from rating'

 $tb=@{requestId=[guid]::NewGuid().ToString();subject="[Kiểm thử] Hỗ trợ Isolation $suffix";message='Tôi cần được giải thích về lịch đặt và biên nhận thanh toán.';referenceKind='booking';referenceId=$booking.id}
 Check ((Call POST '/api/engagement/tickets' $tb $other).Status-eq404) 'support cannot attach another customer private booking'
 $ticket=Need (Call POST '/api/engagement/tickets' $tb $customer) 'create private support'
 foreach($token in @($other,$owner,$employee)){Check ((Call GET "/api/engagement/tickets/$($ticket.id)" $null $token).Status-eq404) 'another account cannot read customer support ticket'}
 Check ((Call GET "/api/engagement/tickets/$($ticket.id)").Status-eq401) 'anonymous cannot read support'
 $reply=@{requestId=[guid]::NewGuid().ToString();revision=$ticket.revision;message='Admin đã nhận thông tin; vui lòng đối chiếu biên nhận cùng chủ sân.'}
 $answered=Need (Call POST "/api/engagement/tickets/$($ticket.id)/messages" $reply $admin) 'admin reply'
 Check ($answered.revision-ne$ticket.revision) 'reply advances parent revision'
 Check ((Call POST "/api/engagement/tickets/$($ticket.id)/messages" $reply $admin).Status-eq200) 'same reply request replays without duplicate message'
 $changed=@{}+$reply;$changed.message='Nội dung khác với cùng mã yêu cầu'
 Check ((Call POST "/api/engagement/tickets/$($ticket.id)/messages" $changed $admin).Status-eq409) 'changed reply replay conflicts'
 $close=@{requestId=[guid]::NewGuid().ToString();revision=$answered.revision;closed=$true;note='Đã giải thích thông tin cho người gửi'}
 $closed=Need (Call POST "/api/engagement/tickets/$($ticket.id)/state" $close $admin) 'close support'
 Check $closed.closed 'admin can close resolved private support'
 Check ((Call POST "/api/engagement/tickets/$($ticket.id)/messages" @{requestId=[guid]::NewGuid().ToString();revision=$closed.revision;message='Không gửi thêm khi yêu cầu đang đóng.'} $customer).Status-eq409) 'closed ticket requires reopening before reply'
 $after=Need (Call GET "/api/bookings/$($booking.id)" $null $customer) 'booking after support'
 Check ($after.paid-and!$after.cancelledAt-and$after.refundAmount-eq0-and$after.total-eq$paid.total) 'support replies and closure never change financial booking state'
 foreach($path in @('posts','groups','reviews','tickets')){Check ((Call GET "/api/engagement/$($path)?page=0" $null $customer).Status-eq400) 'invalid page rejected before query'}
}finally{
 foreach($fixtureId in $fixtureGroups){if($fixtureId-and$admin){try{$g=FixtureGroup $fixtureId;if($g-and$g.state-notin@('suspended','rejected')){$state=if($g.state-eq'pending'){'rejected'}else{'suspended'};$null=Need (Call POST "/api/engagement/admin/groups/$fixtureId/review" @{requestId=[guid]::NewGuid().ToString();revision=$g.revision;state=$state;reason='Kết thúc nhóm fixture kiểm thử riêng'} $admin) 'cleanup group'}}catch{Write-Host 'Fixture group cleanup needs attention';$script:failed+='group cleanup'}}}
 if($vid-and$owner){try{$v=(Need (Call GET '/api/owner/venues' $null $owner) 'cleanup venue')|Where-Object id -eq $vid;$b=@{}+$venueBody;$b.active=$false;$b.revision=$v.revision;$null=Need (Call PUT "/api/owner/venues/$vid" $b $owner) 'close fixture venue'}catch{Write-Host 'Fixture venue cleanup needs attention';$script:failed+='venue cleanup'}}
}
Write-Host "Completed $script:checks engagement isolation checks; $($script:failed.Count) failed. Fixture records retained for audit."
if($script:failed.Count){throw 'Engagement isolation checks failed'}
