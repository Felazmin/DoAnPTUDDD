param([string]$BaseUrl='http://localhost:5006')
$ErrorActionPreference='Stop';$script:checks=0;$vid=$null
function Check($ok,$label){if(!$ok){throw "FAIL $label"};$script:checks++;Write-Output "PASS $label"}
function Call($method,$path,$body=$null,$token=''){
 $p=@{Method=$method;Uri="$BaseUrl$path";SkipHttpErrorCheck=$true;TimeoutSec=30};if($token){$p.Headers=@{Authorization="Bearer $token"}};if($null-ne$body){$p.Body=$body|ConvertTo-Json -Depth 10 -Compress;$p.ContentType='application/json; charset=utf-8'}
 for($i=0;$i-lt4;$i++){$r=Invoke-WebRequest @p;if([int]$r.StatusCode-ne429){break};Write-Output 'Waiting for reauthentication rate window...'|Out-Host;Start-Sleep -Seconds 22}
 $data=$null;if($r.Content){try{$data=$r.Content|ConvertFrom-Json}catch{}};@{Status=[int]$r.StatusCode;Data=$data}
}
function Login($id){$r=Call POST '/api/auth/login' @{identifier=$id;password='Demo1234'};if($r.Status-ne200){throw 'Fixture login failed'};$r.Data.accessToken}
function Venue{((Call GET '/api/owner/venues' $null $owner).Data|Where-Object id -eq $vid)}
function Gallery{(Call GET "/api/owner/venues/$vid/media" $null $owner).Data}
function Upload($kind){$g=Gallery;$r=Invoke-WebRequest -Method POST -Uri "$BaseUrl/api/owner/venues/$vid/media/$kind" -Headers @{Authorization="Bearer $owner"} -Form @{requestId=[guid]::NewGuid().ToString();revision=$g.targetRevision;file=(Get-Item 'D:\PTUDDD\test_do_an\assets\figma\ae34c.png')} -SkipHttpErrorCheck;if([int]$r.StatusCode-ne200){throw "Upload fixture $kind failed"};($r.Content|ConvertFrom-Json).file}
function Submit{$v=Venue;$r=Call POST "/api/owner/venues/$vid/submission" @{requestId=[guid]::NewGuid().ToString();revision=$v.revision;representative='Nguyễn Văn Hùng';note='Hồ sơ kiểm thử tự động';consent=$true} $owner;if($r.Status-ne200){throw "Submit failed $($r.Status): $($r.Data.message)"};$r.Data}
function Decision($s,$state){@{requestId=[guid]::NewGuid().ToString();revision=$s.revision;venueRevision=$s.venueRevision;decision=$state;reason='Đã kiểm tra hồ sơ thử nghiệm';password='Demo1234'}}
try {
 $admin=Login 'admin@nvh.demo';$owner=Login 'owner@nvh.demo';$customer=Login 'demo@nvh.vn';$other=Login 'other-owner@nvh.demo'
 Check ((Call GET '/api/auth/me' $null $admin).Data.role-eq'admin') 'admin role comes from SQL authentication'
 Check ((Call GET '/api/admin/submissions' $null $customer).Status-eq403) 'customer cannot review submissions'
 Check ((Call GET '/api/admin/users' $null $owner).Status-eq403) 'owner cannot enumerate SQL accounts'
 $input=@{requestId=[guid]::NewGuid().ToString();name='Kiểm thử xét duyệt API';address='Địa chỉ dữ liệu kiểm thử, TP.HCM';sport='Cầu lông';phone='0901234567';openHour=6;closeHour=22;active=$true}
 $new=Call POST '/api/owner/venues' $input $owner;$vid=$new.Data.id
 Check ($new.Status-eq201-and$new.Data.hasPublished-eq$false-and$new.Data.reviewState-eq'draft') 'new venue starts unpublished despite active true'
 Check (@((Call GET '/api/venues').Data|Where-Object id -eq $vid).Count-eq0) 'draft omitted from public catalog'
 Check ((Call GET "/api/venues/$vid/availability?date=$((Get-Date).AddDays(1).ToString('yyyy-MM-dd'))" $null $customer).Status-eq404) 'draft availability hidden from customer'
 $invalid=Call POST "/api/owner/venues/$vid/submission" @{requestId=[guid]::NewGuid().ToString();revision=(Venue).revision;representative='Nguyễn Văn Hùng';note='';consent=$true} $owner
 Check ($invalid.Status-eq400) 'submission requires court photo and legal document'
 $c=Call POST "/api/owner/venues/$vid/courts" @{name='Sân thử 1';pricePerHour=120000;active=$true} $owner
 $court=$c.Data.courts[0];$photo=Upload 'photo';$doc=Upload 'document'
 Check ((Call GET "/api/media/$($doc.id)" $null $admin).Status-eq404) 'admin cannot access unsubmitted legal files'
 $s=Submit
 Check ($s.state-eq'pending'-and$s.files.Count-eq2) 'submitted snapshot contains exact photo and legal file'
 Check ((Call GET "/api/media/$($doc.id)" $null $admin).Status-eq200) 'admin can read submitted private evidence'
 Check ((Call GET "/api/media/$($doc.id)" $null $customer).Status-eq404) 'legal document stays private from customer'
 Check ((Call GET "/api/media/$($doc.id)" $null $other).Status-eq404) 'other owner cannot read submitted evidence'
 Check ((Call GET "/api/owner/venues/$vid/submissions" $null $other).Status-eq404) 'other owner cannot read application history'
 $edit=@{}+$input;$edit.revision=(Venue).revision;$edit.name='Không được sửa hồ sơ đang chờ'
 Check ((Call PUT "/api/owner/venues/$vid" $edit $owner).Status-eq409) 'pending profile cannot change under reviewer'
 Check ((Call PUT "/api/owner/venues/$vid/courts/$($court.id)" @{name='Đổi sân chờ';pricePerHour=120000;active=$true;revision=$court.revision} $owner).Status-eq409) 'pending court cannot change under reviewer'
 $g=Gallery
 Check ((Call DELETE "/api/media/$($doc.id)?revision=$([uri]::EscapeDataString($doc.revision))&targetRevision=$([uri]::EscapeDataString($g.targetRevision))" $null $owner).Status-eq409) 'pending document deletion blocked'
 $decision=Decision $s 'supplement';$bad=@{}+$decision;$bad.password='Wrong1234'
 Check ((Call POST "/api/admin/submissions/$($s.id)/decision" $bad $admin).Status-eq400) 'review requires current admin password'
 Check ((Call POST "/api/admin/submissions/$($s.id)/decision" $decision $admin).Status-eq200) 'admin requests supplement'
 Check ((Venue).reviewState-eq'supplement') 'owner sees supplement state from SQL'
 $g=Gallery
 Check ((Call DELETE "/api/media/$($doc.id)?revision=$([uri]::EscapeDataString($doc.revision))&targetRevision=$([uri]::EscapeDataString($g.targetRevision))" $null $owner).Status-eq200) 'owner can replace document after supplement'
 Check ((Call GET "/api/media/$($doc.id)" $null $admin).Status-eq200) 'removed gallery document retained as immutable evidence'
 Check ((Call GET "/api/media/$($doc.id)").Status-eq404) 'retained evidence never public'
 $doc2=Upload 'document';$s2=Submit;$d2=Decision $s2 'approved';$result=Call POST "/api/admin/submissions/$($s2.id)/decision" $d2 $admin
 Check ($result.Status-eq200-and(Venue).hasPublished) 'approved venue becomes published'
 Check ((Call POST "/api/admin/submissions/$($s2.id)/decision" $d2 $admin).Status-eq200) 'same review decision safely replays'
 Check ((Call POST "/api/admin/submissions/$($s2.id)/decision" (Decision $s2 'rejected') $admin).Status-eq409) 'stale competing decision cannot overwrite approval'
 Check (@((Call GET '/api/venues').Data|Where-Object id -eq $vid).Count-eq1) 'approved venue is visible to another device'
 $edit=@{}+$input;$edit.name='Tên đề xuất chưa công bố';$edit.revision=(Venue).revision
 Check ((Call PUT "/api/owner/venues/$vid" $edit $owner).Status-eq200) 'published amendment saved as draft'
 $public=(Call GET '/api/venues').Data|Where-Object id -eq $vid
 Check ($public.name-eq$input.name-and(Venue).draft.name-eq$edit.name) 'public keeps approved name while owner sees draft'
 $s3=Submit
 Check ((Call POST "/api/admin/submissions/$($s3.id)/decision" (Decision $s3 'rejected') $admin).Status-eq200) 'admin may reject amendment'
 Check (((Call GET '/api/venues').Data|Where-Object id -eq $vid).name-eq$input.name) 'rejecting amendment preserves old publication'
 $s4=Submit
 Check ((Call POST "/api/owner/venues/$vid/submission/$($s4.id)/withdraw" @{revision=$s4.revision} $owner).Status-eq200) 'owner can withdraw pending application'
 $s5=Submit
 Check ((Call POST "/api/admin/submissions/$($s5.id)/decision" (Decision $s5 'approved') $admin).Status-eq200) 'resubmitted amendment can be approved'
 Check (((Call GET '/api/venues').Data|Where-Object id -eq $vid).name-eq$edit.name) 'approved amendment replaces public profile'
 $v=Venue;$status=@{requestId=[guid]::NewGuid().ToString();revision=$v.revision;active=$false;reason='Tạm khóa cơ sở kiểm thử';password='Demo1234'}
 Check ((Call POST "/api/admin/venues/$vid/status" $status $admin).Status-eq200) 'admin suspends venue independently of owner active flag'
 Check (@((Call GET '/api/venues').Data|Where-Object id -eq $vid).Count-eq0) 'suspended venue removed from public catalog'
 $v=Venue;$edit.revision=$v.revision;$null=Call PUT "/api/owner/venues/$vid" $edit $owner
 Check ((Venue).adminSuspended) 'owner cannot clear admin suspension'
 $book=@{requestId=[guid]::NewGuid().ToString();courtId=$court.id;date=(Get-Date).AddDays(1).ToString('yyyy-MM-dd');startHour=10;hours=1;contactName='Khách kiểm thử';contactPhone='0901234567';expectedHourlyPrice=120000}
 Check ((Call POST '/api/bookings' $book $customer).Status-eq409) 'suspended venue rejects direct booking request'
 Check ((Call GET '/api/admin/users?page=0' $null $admin).Status-eq400) 'invalid directory page rejected'
 $me=(Call GET '/api/auth/me' $null $admin).Data
 Check ((Call POST "/api/admin/users/$($me.id)/status" @{requestId=[guid]::NewGuid().ToString();revision=$me.revision;active=$false;reason='Không khóa admin chính';password='Demo1234'} $admin).Status-eq400) 'admin cannot lock administrator account'
 $userId=[guid]::NewGuid().ToString();$email="review.$([guid]::NewGuid().ToString('N'))@example.demo"
 $reg=Call POST '/api/auth/register' @{requestId=$userId;name='Kiểm thử tài khoản API xét duyệt';identifier=$email;password='Demo1234';consent=$true;recoveryCode=[Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(20))}
 Check ($reg.Status-eq201) 'isolated customer account created for lock test'
 $token=Login $email;$account=(Call GET '/api/auth/me' $null $token).Data
 $lock=@{requestId=[guid]::NewGuid().ToString();revision=$account.revision;active=$false;reason='Tạm khóa tài khoản kiểm thử';password='Demo1234'}
 Check ((Call POST "/api/admin/users/$userId/status" $lock $admin).Status-eq200) 'admin locks customer account'
 Check ((Call GET '/api/auth/me' $null $token).Status-eq401) 'locking account revokes its existing bearer token'
 Check ((Call POST '/api/auth/login' @{identifier=$email;password='Demo1234'}).Status-eq401) 'inactive account cannot log in again'
}finally{
 if($vid){$v=Venue;if($v.reviewState-eq'pending'){$h=(Call GET "/api/owner/venues/$vid/submissions" $null $owner).Data|Where-Object state -eq pending|Select-Object -First 1;if($h){$null=Call POST "/api/owner/venues/$vid/submission/$($h.id)/withdraw" @{revision=$h.revision} $owner}};$v=Venue;$close=@{}+$input;$close.active=$false;$close.revision=$v.revision;$null=Call PUT "/api/owner/venues/$vid" $close $owner}
}
Write-Output "Completed $script:checks SQL/API review checks. Test venue inactive; audit evidence retained intentionally."
