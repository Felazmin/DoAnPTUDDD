param([string]$BaseUrl='http://localhost:5006',[string]$SqlServer='lpc:(local)',[string]$Database='SportMatchDb')
$ErrorActionPreference='Stop'
$client=[System.Net.Http.HttpClient]::new()
$client.Timeout=[TimeSpan]::FromSeconds(45)
$script:checks=0
$script:requests=[Collections.Generic.HashSet[string]]::new()
$script:groups=[Collections.Generic.List[string]]::new()
$script:posts=[Collections.Generic.List[string]]::new()
$script:tickets=[Collections.Generic.List[string]]::new()
$fixture=[guid]::NewGuid().ToString()
$otherFixture=[guid]::NewGuid().ToString()
$socialFixture=[guid]::NewGuid().ToString()
$tournamentFixture=[guid]::NewGuid().ToString()
function Id { [guid]::NewGuid().ToString() }
function Assert($condition,[string]$label){if(!$condition){throw "FAIL $label"};$script:checks++;Write-Host "PASS $label"}
function Request($method,$path,$token,$body=$null){
    $r=[Net.Http.HttpRequestMessage]::new([Net.Http.HttpMethod]::new($method),"$BaseUrl$path")
    if($token){$r.Headers.Authorization=[Net.Http.Headers.AuthenticationHeaderValue]::new('Bearer',$token)}
    if($null-ne $body){if($body.requestId){$null=$script:requests.Add([string]$body.requestId)};$r.Content=[Net.Http.StringContent]::new(($body|ConvertTo-Json -Depth 15 -Compress),[Text.Encoding]::UTF8,'application/json')}
    return $r
}
function Decode($r){$raw=$r.Content.ReadAsStringAsync().GetAwaiter().GetResult();$json=$null;if($raw){try{$json=ConvertFrom-Json $raw}catch{}};return @{code=[int]$r.StatusCode;json=$json;raw=$raw}}
function Send($method,$path,$token='',$body=$null){Decode ($client.SendAsync((Request $method $path $token $body)).GetAwaiter().GetResult())}
function Good($method,$path,$token='',$body=$null){$r=Send $method $path $token $body;if($r.code-ne 200){throw "Unexpected HTTP $($r.code) $method $path"};return $r.json}
function Login($identifier){for($attempt=0;$attempt-lt8;$attempt++){$r=Send POST '/api/auth/login' '' @{identifier=$identifier;password='Demo1234'};if($r.code-eq 200){return $r.json.accessToken};if($r.code-ne 429){throw "Login failed HTTP $($r.code)"};Start-Sleep -Seconds 10};throw 'Login rate window did not recover'}
function Sql([string]$query){$out=& sqlcmd -S $SqlServer -d $Database -E -I -b -h -1 -W -Q "SET NOCOUNT ON; $query" 2>&1;if($LASTEXITCODE-ne 0){throw "SQL fixture failed: $out"};return ($out -join "`n").Trim()}
function Race($a,$b){$ta=$client.SendAsync($a);$tb=$client.SendAsync($b);return @((Decode ($ta.GetAwaiter().GetResult())),(Decode ($tb.GetAwaiter().GetResult())))}
try {
    Assert ((Good GET '/health/database').status-eq 'ready') 'SQL migrations ready'
    $a=Login 'demo@nvh.vn';$b=Login 'minhphat@nvh.demo';$admin=Login 'admin@nvh.demo';$owner=Login 'owner@nvh.demo';$outsider=Login 'other-owner@nvh.demo';$staff=Login '0909000001'
    Assert ((Send GET '/api/engagement/tickets').code-eq 401) 'private tickets require401'
    Assert ((Send POST '/api/engagement/posts' '' @{requestId=(Id);groupId='public';message='Unauthorized post content'}).code-eq 401) 'writes require401'
    Assert ((Send GET '/api/engagement/admin/reviews' $a).code-eq 403) 'admin moderation role boundary'
    $null=Sql "DECLARE @u uniqueidentifier=(SELECT Id FROM Users WHERE Identifier='demo@nvh.vn'), @o uniqueidentifier=(SELECT Id FROM Users WHERE Identifier='owner@nvh.demo'), @c int=(SELECT MIN(Id) FROM Courts WHERE VenueId='cong-thuong-api'); INSERT Bookings(Id,CustomerId,RequestId,CourtId,Date,StartHour,Hours,HourlyPrice,Total,ContactName,ContactPhone,CreatedAt,PaidAt,PaidBy,Attendance) VALUES('$fixture',@u,NEWID(),@c,DATEADD(day,-3,CONVERT(date,SYSDATETIMEOFFSET())),8,1,120000,120000,N'Engagement SQL fixture','0901234567',SYSDATETIMEOFFSET(),SYSDATETIMEOFFSET(),@o,'completed'),('$otherFixture',@u,NEWID(),@c,DATEADD(day,2,CONVERT(date,SYSDATETIMEOFFSET())),8,1,120000,120000,N'Engagement SQL fixture','0901234567',SYSDATETIMEOFFSET(),NULL,NULL,'pending');"
    $financialBefore=Sql "SELECT CONCAT(Total,':',RefundAmount,':',COALESCE(CONVERT(varchar(40),PaidAt,127),''),':',CancellationState) FROM Bookings WHERE Id='$fixture'"
    $ready=Good GET '/api/engagement/reviewable?page=1' $a
    Assert (@($ready.items|Where-Object id -eq $fixture).Count-eq 1) 'completed paid ended own booking reviewable'
    Assert (@((Good GET '/api/engagement/reviewable' $b).items|Where-Object id -eq $fixture).Count-eq 0) 'other customer reviewable private'
    Assert ((Send POST '/api/engagement/reviews' $b @{requestId=(Id);bookingId=$fixture;stars=5;message='Cannot review another booking'}).code-eq 404) 'review ownership enforced'
    Assert ((Send POST '/api/engagement/reviews' $a @{requestId=(Id);bookingId=$otherFixture;stars=5;message='Cannot review before completing'}).code-eq 409) 'future unpaid booking cannot review'
    $null=Sql "UPDATE Bookings SET Attendance='completed',PaidAt=SYSDATETIMEOFFSET(),PaidBy=(SELECT Id FROM Users WHERE Identifier='owner@nvh.demo') WHERE Id='$otherFixture';"
    Assert ((Send POST '/api/engagement/reviews' $a @{requestId=(Id);bookingId=$otherFixture;stars=5;message='Completed flag cannot bypass end time'}).code-eq 409) 'server end-time check independent of attendance'
    $null=Sql "UPDATE Bookings SET Date=DATEADD(day,-2,CONVERT(date,SYSDATETIMEOFFSET())),CancelledAt=SYSDATETIMEOFFSET(),CancellationState='approved' WHERE Id='$otherFixture';"
    Assert ((Send POST '/api/engagement/reviews' $a @{requestId=(Id);bookingId=$otherFixture;stars=5;message='Cancelled paid completed cannot review'}).code-eq 409) 'cancelled booking cannot review'
    $null=Sql "UPDATE Bookings SET CancelledAt=NULL,CancellationState='none',Attendance='absent' WHERE Id='$otherFixture';"
    Assert ((Send POST '/api/engagement/reviews' $a @{requestId=(Id);bookingId=$otherFixture;stars=5;message='Absent booking cannot review'}).code-eq 409) 'absent booking cannot review'
    $null=Sql "UPDATE Bookings SET Attendance='completed',PaidAt=NULL,PaidBy=NULL WHERE Id='$otherFixture';"
    Assert ((Send POST '/api/engagement/reviews' $a @{requestId=(Id);bookingId=$otherFixture;stars=5;message='Unpaid completed booking cannot review'}).code-eq 409) 'unpaid completed booking cannot review'
    foreach($bad in @(@{stars=0;message='Valid message length'},@{stars=6;message='Valid message length'},@{stars=5;message='short'},@{stars=5;message=('x'*1001)})){
        Assert ((Send POST '/api/engagement/reviews' $a @{requestId=(Id);bookingId=$fixture;stars=$bad.stars;message=$bad.message}).code-eq 400) 'review stars/message validation'
    }
    $r1=@{requestId=(Id);bookingId=$fixture;stars=5;message='Trải nghiệm cầu lông rất tốt'};$r2=$r1.Clone();$r2.requestId=Id
    $race=Race (Request POST '/api/engagement/reviews' $a $r1) (Request POST '/api/engagement/reviews' $a $r2)
    Assert (@($race|Where-Object code -eq 200).Count-eq 1-and@($race|Where-Object code -eq 409).Count-eq 1) 'concurrent same-booking reviews exactly one succeeds'
    $won=if($race[0].code-eq 200){$r1}else{$r2};$review=($race|Where-Object code -eq 200).json
    Assert ((Good POST '/api/engagement/reviews' $a $won).revision-eq $review.revision) 'review UUID exact retry'
    $bad=$won.Clone();$bad.stars=4
    Assert ((Send POST '/api/engagement/reviews' $a $bad).code-eq 409) 'UUID payload mismatch conflicts'
    Assert ((Send POST '/api/engagement/posts' $a @{requestId=$won.requestId;groupId='public';message='Cross resource UUID collision'}).code-eq 409) 'global cross-resource UUID collision'
    $shared=Id
    $race=Race (Request POST '/api/engagement/posts' $a @{requestId=$shared;groupId='public';message='Concurrent global UUID post fixture'}) (Request POST '/api/engagement/tickets' $b @{requestId=$shared;subject='UUID race';message='Concurrent global UUID ticket fixture';referenceKind='none'})
    if($race[0].code-eq 200){$script:posts.Add($shared)};if($race[1].code-eq 200){$script:tickets.Add($shared)}
    Assert (@($race|Where-Object code -eq 200).Count-eq 1-and@($race|Where-Object code -eq 409).Count-eq 1) 'concurrent cross-resource UUID exactly one winner'
    $public=Good GET '/api/engagement/reviews?venue=cong-thuong-api'
    $pv=@($public.items|Where-Object id -eq $review.id)[0]
    Assert ($null-eq $pv.bookingId-and$null-eq $pv.reason-and!$pv.PSObject.Properties['authorId']) 'public review private identifiers redacted'
    Assert (@((Good GET '/api/engagement/own-reviews' $a).items|Where-Object bookingId -eq $fixture).Count-eq 1) 'own review history contains private booking'
    $hidden=Good POST "/api/engagement/admin/reviews/$($review.id)/moderate" $admin @{requestId=(Id);revision=$review.revision;hidden=$true;reason='Ẩn để kiểm tra nội dung'}
    $after=Good GET '/api/engagement/reviews?venue=cong-thuong-api'
    Assert ($after.count-eq ($public.count-1)-and@($after.items|Where-Object id -eq $review.id).Count-eq 0) 'hidden review excluded from count and public list'
    $venue=@(Good GET '/api/venues'|Where-Object id -eq 'cong-thuong-api')[0]
    Assert ($venue.reviewCount-eq $after.count-and$venue.rating-eq $after.average) 'venue rating/count use identical visible predicate'
    Assert ((Send POST "/api/engagement/admin/reviews/$($review.id)/moderate" $admin @{requestId=(Id);revision=$review.revision;hidden=$false;reason='Stale revision rejected'}).code-eq 409) 'review stale revision rejected'
    $restored=Good POST "/api/engagement/admin/reviews/$($review.id)/moderate" $admin @{requestId=(Id);revision=$hidden.revision;hidden=$false;reason='Khôi phục nội dung hợp lệ'}
    Assert ($restored.hidden-eq $false) 'admin review restore'
    $seed=Good GET '/api/engagement/groups'
    Assert (@($seed.items|Where-Object id -in 'badminton','morning').Count-eq 2) 'two natural public seed groups'
    $g=Good POST '/api/engagement/groups' $a @{requestId=(Id);name='Kiểm thử nhóm cầu lông';description='Nhóm kiểm thử SQL và giới hạn thành viên';capacity=2};$script:groups.Add($g.id)
    Assert ($g.state-eq 'pending'-and$g.members-eq 1-and$g.joined) 'new group pending with creator seat'
    $g=Good POST "/api/engagement/admin/groups/$($g.id)/review" $admin @{requestId=(Id);revision=$g.revision;state='approved';reason='Duyệt nhóm kiểm thử'}
    $j1=@{requestId=(Id);revision=$g.revision;joined=$true};$j2=@{requestId=(Id);revision=$g.revision;joined=$true}
    $race=Race (Request POST "/api/engagement/groups/$($g.id)/membership" $b $j1) (Request POST "/api/engagement/groups/$($g.id)/membership" $owner $j2)
    Assert (@($race|Where-Object code -eq 200).Count-eq 1-and@($race|Where-Object code -eq 409).Count-eq 1) 'serialized last-seat membership race'
    $g=($race|Where-Object code -eq 200).json;$joiner=if($race[0].code-eq 200){$b}else{$owner};$joinBody=if($race[0].code-eq 200){$j1}else{$j2}
    Assert ($g.members-eq 2) 'group capacity respected'
    Assert ((Good POST "/api/engagement/groups/$($g.id)/membership" $joiner $joinBody).revision-eq $g.revision) 'membership retry precedes stale revision'
    $post=Good POST '/api/engagement/posts' $joiner @{requestId=(Id);groupId=$g.id;message='Thành viên chia sẻ lịch tập cầu lông'};$script:posts.Add($post.id)
    Assert ((Send PUT "/api/engagement/posts/$($post.id)" $a @{requestId=(Id);groupId=$g.id;revision=$post.revision;message='Another author cannot edit this post'}).code-eq 404) 'post author-only edits'
    $post=Good POST "/api/engagement/admin/posts/$($post.id)/moderate" $admin @{requestId=(Id);revision=$post.revision;hidden=$true;reason='Tạm ẩn kiểm thử nội dung'}
    $post=Good PUT "/api/engagement/posts/$($post.id)" $joiner @{requestId=(Id);groupId=$g.id;revision=$post.revision;message='Nội dung đã chỉnh sửa vẫn phải giữ ẩn'}
    Assert ($post.hidden) 'author edit cannot auto-unhide'
    Assert (@((Good GET "/api/engagement/posts?group=$($g.id)").items|Where-Object id -eq $post.id).Count-eq 0) 'hidden posts excluded publicly'
    Assert ((Send PUT "/api/engagement/posts/$($post.id)" $joiner @{requestId=(Id);groupId='public';revision=$post.revision;message='Moving group is not permitted'}).code-eq 409) 'post group immutable'
    $post=Good POST "/api/engagement/admin/posts/$($post.id)/moderate" $admin @{requestId=(Id);revision=$post.revision;hidden=$false;reason='Khôi phục sau kiểm thử'}
    $post=Good POST "/api/engagement/posts/$($post.id)/delete" $joiner @{requestId=(Id);revision=$post.revision}
    Assert ($post.deleted-and@((Good GET "/api/engagement/posts?group=$($g.id)").items|Where-Object id -eq $post.id).Count-eq 0) 'soft-delete excludes public post'
    $g=Good POST "/api/engagement/admin/groups/$($g.id)/review" $admin @{requestId=(Id);revision=$g.revision;state='suspended';reason='Tạm ngừng nhóm kiểm thử'}
    Assert ((Send POST '/api/engagement/posts' $joiner @{requestId=(Id);groupId=$g.id;message='Suspended group cannot receive posts'}).code-eq 404) 'suspended group cannot receive posts'
    $g=Good POST "/api/engagement/groups/$($g.id)/membership" $joiner @{requestId=(Id);revision=$g.revision;joined=$false}
    Assert (!$g.joined-and$g.members-eq 1) 'member can leave suspended group'
    $pg=Good POST '/api/engagement/groups' $a @{requestId=(Id);name='Nhóm có duyệt thành viên';description='Nhóm riêng kiểm thử duyệt thành viên';capacity=2;requiresApproval=$true};$script:groups.Add($pg.id)
    $pg=Good POST "/api/engagement/admin/groups/$($pg.id)/review" $admin @{requestId=(Id);revision=$pg.revision;state='approved';reason='Duyệt nhóm có yêu cầu duyệt'}
    $pg=Good POST "/api/engagement/groups/$($pg.id)/membership" $b @{requestId=(Id);revision=$pg.revision;joined=$true}
    Assert ($pg.membershipState-eq 'pending'-and!$pg.joined-and$pg.members-eq 1) 'pending membership does not reserve capacity'
    Assert ((Send POST '/api/engagement/posts' $b @{requestId=(Id);groupId=$pg.id;message='Pending member cannot publish yet'}).code-eq 404) 'pending member cannot post'
    $members=Good GET "/api/engagement/groups/$($pg.id)/members?state=pending" $a;$member=$members.items[0]
    Assert ($members.total-eq 1-and!$member.PSObject.Properties['userId']) 'owner member queue exposes opaque IDs'
    Assert ((Send GET "/api/engagement/groups/$($pg.id)/members" $b).code-eq 404) 'member queue private to owner/admin'
    $approved=Good POST "/api/engagement/groups/$($pg.id)/members/$($member.id)/review" $a @{requestId=(Id);revision=$member.revision;approve=$true;note='Chấp nhận thành viên mới'}
    Assert ($approved.member.state-eq 'approved'-and$approved.group.members-eq 2) 'owner approves pending member within capacity'
    $edited=Good PUT "/api/engagement/groups/$($pg.id)" $a @{requestId=(Id);revision=$approved.group.revision;name='Nhóm đã chỉnh sửa';description='Nội dung chỉnh sửa cần duyệt lại';capacity=2;requiresApproval=$true}
    Assert ($edited.state-eq 'pending') 'approved group edit requires admin review'
    foreach($roleToken in @($a,$owner,$staff,$admin)){
        $t=Good POST '/api/engagement/tickets' $roleToken @{requestId=(Id);subject='Yêu cầu hỗ trợ';message='Nội dung hỗ trợ riêng cho người tạo';referenceKind='none'};$script:tickets.Add($t.id)
        Assert ($t.requesterName-and$t.requesterRole) 'all roles create own private support'
    }
    $t=Good POST '/api/engagement/tickets' $a @{requestId=(Id);subject='Hỗ trợ lịch sân';message='Kiểm tra tham chiếu lịch sân đã hoàn tất';referenceKind='booking';referenceId=$fixture};$script:tickets.Add($t.id)
    Assert ((Send GET "/api/engagement/tickets/$($t.id)" $b).code-eq 404) 'ticket detail private to creator/admin'
    Assert ((Send GET "/api/engagement/tickets/$($t.id)/messages" $b).code-eq 404) 'ticket messages private to creator/admin'
    Assert ((Send POST '/api/engagement/tickets' $b @{requestId=(Id);subject='Private order';message='Another customer cannot link this order';referenceKind='booking';referenceId=$fixture}).code-eq 404) 'other customer cannot link private booking'
    Assert ((Send POST '/api/engagement/tickets' $outsider @{requestId=(Id);subject='Private order';message='Unrelated owner cannot link this order';referenceKind='booking';referenceId=$fixture}).code-eq 404) 'unrelated owner cannot link private booking'
    foreach($roleToken in @($owner,$staff)){$linked=Good POST '/api/engagement/tickets' $roleToken @{requestId=(Id);subject='Scoped booking';message='Assigned venue owner or staff reference';referenceKind='booking';referenceId=$fixture};$script:tickets.Add($linked.id);Assert ($linked.referenceId-eq $fixture) 'assigned owner/staff can link booking'}
    foreach($kind in @('social','tournament')){
        $eventId=if($kind-eq 'social'){$socialFixture}else{$tournamentFixture}
        $eventTable=if($kind-eq 'social'){'SocialEvents'}else{'TournamentEvents'};$orderTable=if($kind-eq 'social'){'SocialOrders'}else{'TournamentOrders'}
        $extraCols=if($kind-eq 'tournament'){',TeamName,PartnerName,BirthYear,Email,SkillLevel,AcceptedTerms'}else{''};$extraValues=if($kind-eq 'tournament'){",N'Nhóm kiểm thử',N'Bạn cùng đội',2000,'fixture@example.test','3.0',1"}else{''}
        $null=Sql "DECLARE @u uniqueidentifier=(SELECT Id FROM Users WHERE Identifier='demo@nvh.vn'); INSERT $eventTable(Id,VenueId,Title,Description,Start,Minutes,Capacity,Price,Active,CreatedAt,CancelReason,CreateHash) VALUES('$eventId','cong-thuong-api',N'Engagement reference fixture',N'Private reference integration fixture',DATEADD(day,5,SYSDATETIMEOFFSET()),60,8,10000,0,SYSDATETIMEOFFSET(),'','fixture'); INSERT $orderTable(Id,EventId,CustomerId,Quantity,UnitPrice,Total,EventTitle,VenueName,VenueAddress,Start,Minutes,ContactName,ContactPhone,Note,CreatedAt,Deadline,PaymentState,CancellationState,CancelReason,ReviewNote,RefundAmount,RefundMethod,RefundReference,QrSecret,CreateHash$extraCols) VALUES('$eventId','$eventId',@u,1,10000,10000,N'Engagement reference fixture',N'Sân kiểm thử',N'Địa chỉ kiểm thử',DATEADD(day,5,SYSDATETIMEOFFSET()),60,N'Người kiểm thử','0901234567','',SYSDATETIMEOFFSET(),DATEADD(day,5,SYSDATETIMEOFFSET()),'awaiting_proof','none','','',0,'','','fixture','fixture'$extraValues);"
        $before=Sql "SELECT CONCAT(Total,':',RefundAmount,':',PaymentState,':',CancellationState) FROM $orderTable WHERE Id='$eventId';"
        foreach($roleToken in @($a,$owner,$staff)){
            $linked=Good POST '/api/engagement/tickets' $roleToken @{requestId=(Id);subject='Private reference';message='Own or assigned venue reference validation';referenceKind=$kind;referenceId=$eventId};$script:tickets.Add($linked.id)
            Assert ($linked.referenceId-eq $eventId) "$kind creator/owner/assigned staff reference permitted"
        }
        foreach($roleToken in @($b,$outsider,$admin)){
            Assert ((Send POST '/api/engagement/tickets' $roleToken @{requestId=(Id);subject='Forbidden reference';message='Must not link unrelated private order';referenceKind=$kind;referenceId=$eventId}).code-eq 404) "$kind unrelated customer/owner/admin reference denied404"
        }
        $after=Sql "SELECT CONCAT(Total,':',RefundAmount,':',PaymentState,':',CancellationState) FROM $orderTable WHERE Id='$eventId';"
        Assert ($before-eq $after) "$kind support leaves financial state unchanged"
    }
    $reply=@{requestId=(Id);revision=$t.revision;message='Phản hồi hỗ trợ đầu tiên'};$oldrev=$t.revision
    $t=Good POST "/api/engagement/tickets/$($t.id)/messages" $a $reply
    Assert ($t.revision-ne $oldrev-and$t.messagesTotal-eq 1) 'reply bumps ticket revision'
    Assert ((Good POST "/api/engagement/tickets/$($t.id)/messages" $a $reply).revision-eq $t.revision) 'reply exact retry snapshot'
    Assert ((Send POST "/api/engagement/tickets/$($t.id)/messages" $admin @{requestId=(Id);revision=$oldrev;message='Stale reply'}).code-eq 409) 'stale reply conflicts'
    Assert ((Send POST "/api/engagement/tickets/$($t.id)/messages" $b @{requestId=(Id);revision=$t.revision;message='Private reply denied'}).code-eq 404) 'third-party cannot reply'
    for($i=0;$i-lt21;$i++){$t=Good POST "/api/engagement/tickets/$($t.id)/messages" $admin @{requestId=(Id);revision=$t.revision;message="Phản hồi quản trị số $i"}}
    Assert ($t.messages.Count-eq 20-and$t.messagesTotal-eq 22) 'ticket detail messages bounded20'
    $mp=Good GET "/api/engagement/tickets/$($t.id)/messages?page=2" $a
    Assert ($mp.items.Count-eq 2-and$mp.total-eq 22) 'private message page2 stable total'
    $t=Good POST "/api/engagement/tickets/$($t.id)/state" $admin @{requestId=(Id);revision=$t.revision;closed=$true;note='Đã giải quyết yêu cầu hỗ trợ'}
    Assert ($t.closed-and!$t.canReply-and$t.stateNote-eq 'Đã giải quyết yêu cầu hỗ trợ') 'close stores visible state note'
    Assert ((Send POST "/api/engagement/tickets/$($t.id)/messages" $a @{requestId=(Id);revision=$t.revision;message='Closed reply'}).code-eq 409) 'closed tickets cannot receive replies'
    $t=Good POST "/api/engagement/tickets/$($t.id)/state" $a @{requestId=(Id);revision=$t.revision;closed=$false;note='Cần kiểm tra thêm thông tin'}
    Assert (!$t.closed-and$t.canReply) 'creator can reopen'
    for($i=0;$i-lt21;$i++){$pp=Good POST '/api/engagement/posts' $a @{requestId=(Id);groupId='public';message="Phân trang nội dung SQL số $i"};$script:posts.Add($pp.id)}
    $p1=Good GET '/api/engagement/posts?page=1&search=Phan%20trang';$p2=Good GET '/api/engagement/posts?page=2&search=Phan%20trang';$again=Good GET '/api/engagement/posts?page=1&search=Phan%20trang'
    Assert ($p1.items.Count-eq 20-and$p2.items.Count-eq 1-and$p1.total-eq 21-and@($p1.items.id|Where-Object {$_-in $p2.items.id}).Count-eq 0) 'post pagination20 no duplicates between pages'
    Assert (($p1.items.id-join',')-eq ($again.items.id-join',')) 'post page order stable across reads'
    $financialAfter=Sql "SELECT CONCAT(Total,':',RefundAmount,':',COALESCE(CONVERT(varchar(40),PaidAt,127),''),':',CancellationState) FROM Bookings WHERE Id='$fixture'"
    Assert ($financialBefore-eq $financialAfter) 'support leaves booking financial state untouched'
    foreach($path in @('reviews','posts','groups','tickets','own-reviews','reviewable','admin/reviews','admin/posts','admin/groups')){
        Assert ((Send GET "/api/engagement/${path}?page=0" $admin).code-eq 400) "bounded page $path"
        Assert ((Send GET "/api/engagement/${path}?page=10001" $admin).code-eq 400) "upper page bound $path"
    }
    foreach($path in @('reviews','posts','groups','tickets','admin/reviews','admin/posts','admin/groups')){Assert ((Send GET "/api/engagement/${path}?search=$('x'*101)" $admin).code-eq 400) "search length bound $path"}
    $search=Good GET '/api/engagement/groups?search=cau%20long'
    Assert (@($search.items|Where-Object id -eq 'badminton').Count-eq 1) 'accent-in sensitive Vietnamese SQL search'
    Write-Host "Completed $script:checks SQL-backed engagement checks."
} finally {
    $client.Dispose()
    # Remove only this run's UUID-tagged fixtures; never alter existing users/passwords.
    $req=($script:requests|ForEach-Object{"'$_'"})-join','
    $grp=($script:groups|ForEach-Object{"'$_'"})-join','
    $pst=($script:posts|ForEach-Object{"'$_'"})-join','
    $tkt=($script:tickets|ForEach-Object{"'$_'"})-join','
    $cleanup="DELETE FROM EngagementReview WHERE BookingId IN ('$fixture','$otherFixture'); DELETE FROM Bookings WHERE Id IN ('$fixture','$otherFixture'); DELETE FROM SocialOrders WHERE Id='$socialFixture'; DELETE FROM SocialEvents WHERE Id='$socialFixture'; DELETE FROM TournamentOrders WHERE Id='$tournamentFixture'; DELETE FROM TournamentEvents WHERE Id='$tournamentFixture';"
    if($req){$cleanup+="DELETE FROM EngagementAction WHERE Id IN ($req);"}
    if($pst){$cleanup+="DELETE FROM CommunityPost WHERE Id IN ($pst);"}
    if($grp){$cleanup+="DELETE FROM CommunityMember WHERE GroupId IN ($grp); DELETE FROM CommunityGroup WHERE Id IN ($grp);"}
    if($tkt){$cleanup+="DELETE FROM SupportMessage WHERE TicketId IN ($tkt); DELETE FROM SupportTicket WHERE Id IN ($tkt);"}
    $null=Sql $cleanup
}



