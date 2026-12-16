param([string]$BaseUrl='http://127.0.0.1:5091')
$ErrorActionPreference='Stop'
if($env:Testing__ExpectedDatabase -notmatch '^SportMatchPaymentChecks_[0-9a-f]{32}$'){throw 'Isolated database required.'}
$script:checks=0
function Check($ok,$name){if(!$ok){throw "FAIL $name"};$script:checks++;Write-Output "PASS $name"}
function Api($method,$path,$body=$null,$token=''){
 $p=@{Method=$method;Uri="$BaseUrl$path";SkipHttpErrorCheck=$true;TimeoutSec=30}
 if($token){$p.Headers=@{Authorization="Bearer $token"}}
 if($null-ne$body){$p.Body=ConvertTo-Json -InputObject $body -Depth 15 -Compress;$p.ContentType='application/json; charset=utf-8'}
 $r=Invoke-WebRequest @p;$data=$null;try{$data=$r.Content|ConvertFrom-Json}catch{}
 @{Status=[int]$r.StatusCode;Data=$data}
}
function Need($r){if($r.Status-notin@(200,201)){throw "Unexpected HTTP $($r.Status); body withheld"};$r.Data}
function Login($id){(Need (Api POST '/api/auth/login' @{identifier=$id;password='Demo1234'})).accessToken}
$owner=Login 'owner@nvh.demo';$other=Login 'other-owner@nvh.demo';$admin=Login 'admin@nvh.demo';$customer=Login 'demo@nvh.vn';$staff=Login '0909000002'
$date=[datetime]::UtcNow.AddHours(7).Date.AddDays(20).ToString('yyyy-MM-dd')
$availability=Need (Api GET "/api/venues/cong-thuong-api/availability?date=$date" $null $customer)
$court=$availability.courts[0]
foreach($hour in @(8,9)){
 $price=@($court.slots|Where-Object hour -eq $hour)[0].price
 $order=@{requestId=[guid]::NewGuid().ToString();courtId=$court.id;date=$date;startHour=$hour;hours=1;contactName='Khách dữ liệu riêng bước 7';contactPhone='0901234567';expectedHourlyPrice=$price;expectedHourlyRates=@($price);paymentMethod='onsite'}
 $null=Need (Api POST '/api/bookings' $order $customer)
}
foreach($kind in @('social','tournaments')){
 $hour=if($kind-eq'social'){14}else{15}
 $event=@{requestId=[guid]::NewGuid().ToString();venueId='cong-thuong-api';title="Hoạt động kiểm thử $kind";description='Hoạt động trong database thử riêng bước 7';start="${date}T${hour}:00:00+07:00";minutes=60;capacity=4;price=100000;active=$true;courtIds=@($court.id)}
 $null=Need (Api POST "/api/$kind/events" $event $owner)
}
Check ((Api GET '/api/engagement/manage/court-types' $null $customer).Status-eq403) 'customer cannot manage types'
Check ((Api GET '/api/engagement/manage/court-types' $null $staff).Status-eq403) 'employee cannot manage types'
$inputBody=@{requestId=[guid]::NewGuid().ToString();name='Sân kiểm thử bước 7';sport='Cầu lông';description='Danh mục tạo trong database thử riêng';revision=''}
$bad=@{}+$inputBody;$bad.sport='Unknown';Check ((Api POST '/api/engagement/court-types' $bad $owner).Status-eq400) 'unsupported sport rejected'
Check ((Api POST '/api/engagement/court-types' $inputBody $admin).Status-eq403) 'admin cannot impersonate owner proposer'
$type=Need (Api POST '/api/engagement/court-types' $inputBody $owner)
Check ($type.state-eq'draft'-and$type.own) 'owner saves draft type'
Check ((Api POST '/api/engagement/court-types' $inputBody $owner).Status-eq200) 'draft creation retry is idempotent'
Check ((Need (Api GET '/api/engagement/manage/court-types' $null $owner)).total-eq1) 'creation retry leaves one type'
Check ((Need (Api GET '/api/engagement/manage/court-types' $null $other)).total-eq0) 'another owner cannot list private draft'
Check ((Need (Api GET '/api/engagement/court-types')).total-eq0) 'public catalog excludes drafts'
$copy=@{}+$inputBody;$copy.requestId=[guid]::NewGuid().ToString();$copy.name='SÂN KIỂM THỬ BƯỚC 7'
Check ((Api POST '/api/engagement/court-types' $copy $other).Status-eq409) 'global sport and normalized name uniqueness enforced'
$edit=@{}+$inputBody;$edit.requestId=[guid]::NewGuid().ToString();$edit.revision=$type.revision;$edit.description='Mô tả đã bổ sung trên máy chủ'
Check ((Api PUT "/api/engagement/court-types/$($type.id)" $edit $other).Status-eq404) 'foreign owner cannot edit type'
$edited=Need (Api PUT "/api/engagement/court-types/$($type.id)" $edit $owner)
$stale=@{}+$edit;$stale.requestId=[guid]::NewGuid().ToString()
Check ((Api PUT "/api/engagement/court-types/$($type.id)" $stale $owner).Status-eq409) 'stale type edit rejected'
$submit=@{requestId=[guid]::NewGuid().ToString();revision=$edited.revision;state='pending';reason=''}
$pending=Need (Api POST "/api/engagement/court-types/$($type.id)/transition" $submit $owner)
Check ($pending.state-eq'pending') 'owner submits draft for review'
Check ((Need (Api GET '/api/engagement/manage/court-types?state=pending' $null $admin)).total-eq1) 'admin pending queue reads server type'
$decision=@{requestId=[guid]::NewGuid().ToString();revision=$pending.revision;state='approved';reason=''}
Check ((Api POST "/api/engagement/court-types/$($type.id)/transition" $decision $owner).Status-eq409) 'owner cannot approve own proposal'
Check ((Api POST "/api/engagement/court-types/$($type.id)/transition" $decision $admin).Status-eq400) 'admin review requires reason'
$decision.reason='Đã kiểm tra thông tin loại sân'
$approved=Need (Api POST "/api/engagement/court-types/$($type.id)/transition" $decision $admin)
Check ($approved.state-eq'approved') 'admin approves type'
Check ((Api POST "/api/engagement/court-types/$($type.id)/transition" $decision $admin).Status-eq200) 'admin decision retry is idempotent'
Check ((Need (Api GET '/api/engagement/court-types')).total-eq1) 'approved type visible in public catalog'
$stale.revision=$approved.revision;$stale.requestId=[guid]::NewGuid().ToString()
Check ((Api PUT "/api/engagement/court-types/$($type.id)" $stale $owner).Status-eq409) 'approved type cannot be silently edited by owner'
$pause=@{requestId=[guid]::NewGuid().ToString();revision=$approved.revision;state='suspended';reason='Tạm ngừng để kiểm tra lại'}
$suspended=Need (Api POST "/api/engagement/court-types/$($type.id)/transition" $pause $admin)
Check ($suspended.state-eq'suspended'-and(Need (Api GET '/api/engagement/court-types')).total-eq0) 'suspension removes type from public selection'
$pause.requestId=[guid]::NewGuid().ToString();$pause.revision=$suspended.revision;$pause.state='approved'
Check ((Need (Api POST "/api/engagement/court-types/$($type.id)/transition" $pause $admin)).state-eq'approved') 'admin reopens suspended type'
Check ((Api GET '/api/engagement/manage/court-types?page=0' $null $admin).Status-eq400) 'type page validation enforced'
Check ((Api GET '/api/engagement/admin/activities' $null $owner).Status-eq403) 'owner cannot read global activity registry'
$activities=Need (Api GET '/api/engagement/admin/activities' $null $admin)
Check ($activities.total-eq2-and@($activities.items).Count-eq2) 'admin combined activity query executes on SQL with both event sources'
Check ((Api GET '/api/engagement/admin/activities?kind=invalid' $null $admin).Status-eq400) 'activity filter validation enforced'
$tournaments=Need (Api GET '/api/engagement/admin/activities?kind=tournament' $null $admin)
Check ($tournaments.total-eq1-and@($tournaments.items|Where-Object kind -ne 'tournament').Count-eq0) 'activity kind filter does not mix sources'
Check ((Api GET '/api/owner/customers' $null $customer).Status-eq403) 'customer cannot read owner customer directory'
Check ((Api GET '/api/owner/customers' $null $staff).Status-eq403) 'schedule-only staff cannot read customer aggregate'
$customers=Need (Api GET '/api/owner/customers' $null $owner)
Check ($customers.total-eq1-and$customers.items[0].bookings-eq2-and$customers.items[0].name-eq'Khách dữ liệu riêng bước 7') 'owner customer aggregation executes on SQL with complete booking totals'
Check ((Api GET '/api/owner/customers?filter=invalid' $null $owner).Status-eq400) 'customer filter validation enforced'
$returning=Need (Api GET '/api/owner/customers?filter=returning' $null $owner)
Check (@($returning.items|Where-Object bookings -le 1).Count-eq0) 'returning customer filter uses server totals'
$foreign=Need (Api GET '/api/owner/customers' $null $other)
Check ($foreign.total-eq0) 'other owner cannot see customers of seeded owner venues'
Write-Output "Completed $script:checks role completion HTTP checks."
