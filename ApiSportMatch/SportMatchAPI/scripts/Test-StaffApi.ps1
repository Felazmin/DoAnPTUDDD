param([string]$BaseUrl='http://localhost:5006',[switch]$AttendanceFixture,[string]$SqlServer='lpc:(local)')
. (Join-Path $PSScriptRoot 'Approve-TestVenue.ps1')
$ErrorActionPreference='Stop';$script:checks=0
function Call([string]$Method,[string]$Path,$Body=$null,[string]$Token='') {
  $p=@{Method=$Method;Uri="$BaseUrl$Path";SkipHttpErrorCheck=$true;TimeoutSec=30}
  if($Token){$p.Headers=@{Authorization="Bearer $Token"}}
  if($null-ne$Body){$p.Body=ConvertTo-Json -InputObject $Body -Depth 15 -Compress;$p.ContentType='application/json; charset=utf-8'}
  for($attempt=0;$attempt-lt4;$attempt++){$r=Invoke-WebRequest @p;if([int]$r.StatusCode-ne429){break};Write-Output 'Waiting for fixture rate window...'|Out-Host;Start-Sleep -Seconds 22};$d=$null;if($r.Content){try{$d=ConvertFrom-Json -InputObject $r.Content}catch{}}
  @{Status=[int]$r.StatusCode;Data=$d}
}
function Check($Ok,[string]$Label){if(!$Ok){throw "FAIL $Label"};$script:checks++;Write-Output "PASS $Label"}
function Login($Id,$Password='Demo1234'){$r=Call POST '/api/auth/login' @{identifier=$Id;password=$Password};if($r.Status-ne200){throw "Login failed: $($r.Status)"};$r.Data.accessToken}
$owner=Login 'owner@nvh.demo';$other=Login 'other-owner@nvh.demo';$customer=Login 'demo@nvh.vn';$viewer=Login '0909000002'
$phone='09'+(Get-Random -Minimum 10000000 -Maximum 99999999);$sid=[guid]::NewGuid().ToString()
$venueInput=@{requestId=[guid]::NewGuid().ToString();name="Kiểm thử nhân viên API $($sid.Substring(0,8))";address='73/1 Nguyễn Đỗ Cung, Tây Thạnh, TP.HCM';sport='Cầu lông';phone='0901234567';openHour=0;closeHour=24;active=$true}
$v=(Call POST '/api/owner/venues' $venueInput $owner).Data;$vid=$v.id
$staffInput=@{requestId=$sid;name='Nhân viên kiểm thử phân quyền';phone=$phone;position='Điều phối kiểm thử';active=$true;permissions=@('schedule','attendance','onsite','refund','reports');venueIds=@($vid);password='Demo1234'}
function Staff{((Call GET '/api/owner/employees' $null $owner).Data|Where-Object id -eq $sid)}
function Change($Permissions,$Active=$true,$Password=''){$current=Staff;$body=@{}+$staffInput;$body.Remove('password');$body.permissions=$Permissions;$body.active=$Active;$body.revision=$current.revision;if($Password){$body.password=$Password};Call PUT "/api/owner/employees/$sid" $body $owner}
function Book($Hour){$body=@{requestId=[guid]::NewGuid().ToString();courtId=$script:cid;date=[DateTime]::UtcNow.AddHours(7).Date.AddDays(5).ToString('yyyy-MM-dd');startHour=$Hour;hours=1;contactName='Khách kiểm thử nhân viên';contactPhone='0901234567';expectedHourlyPrice=120000};$r=Call POST '/api/bookings' $body $customer;if($r.Status-ne201){throw "Booking fixture failed $($r.Status)"};$r.Data}
try{
  Check ((Call GET '/api/owner/employees' $null $customer).Status-eq403) 'customer cannot manage employees'
  Check (@((Call GET '/api/owner/employees' $null $owner).Data|Where-Object phone -in @('0909000001','0909000002','0909000003')).Count-eq3) 'three seeded employees exist'
  Check ((Call POST '/api/owner/employees' $staffInput $other).Status-eq400) 'owner cannot assign another owners venue'
  $bad=@{}+$staffInput;$bad.password='short';Check ((Call POST '/api/owner/employees' $bad $owner).Status-eq400) 'short password rejected'
  $bad=@{}+$staffInput;$bad.permissions=@('onsite');Check ((Call POST '/api/owner/employees' $bad $owner).Status-eq400) 'action permission requires schedule'
  $created=Call POST '/api/owner/employees' $staffInput $owner;Check ($created.Status-eq200) 'owner creates employee with explicit venue scope'
  Check ((Call POST '/api/owner/employees' $staffInput $owner).Status-eq200) 'employee create retry idempotent'
  $bad=@{}+$staffInput;$bad.requestId=[guid]::NewGuid().ToString();Check ((Call POST '/api/owner/employees' $bad $owner).Status-eq409) 'duplicate phone rejected'
  $employee=Login $phone
  $me=(Call GET '/api/auth/me' $null $employee).Data;Check ($me.role-eq'employee'-and$me.permissions.Count-eq5-and$me.venueIds[0]-eq$vid) 'employee receives current DB permissions'
  Check ((Call POST '/api/owner/venues' $venueInput $employee).Status-eq403) 'employee cannot create venues'
  Check ((Call GET '/api/owner/employees' $null $employee).Status-eq403) 'employee cannot read staff directory'
  $script:cid=(Call POST "/api/owner/venues/$vid/courts" @{name='Sân kiểm thử';pricePerHour=120000;active=$true} $owner).Data.courts[0].id
  Approve-TestVenue $BaseUrl $owner $vid
  $start=[DateTime]::UtcNow.AddHours(7).Date.AddDays(2).ToString('yyyy-MM-dd')+'T08:00:00+07:00'
  $shiftInput=@{requestId=[guid]::NewGuid().ToString();userId=$sid;venueId=$vid;start=$start;hours=8;note='Ca kiểm thử riêng'}
  Check ((Call POST '/api/staff/shifts' $shiftInput $employee).Status-eq403) 'employee cannot assign own shifts'
  $shift=Call POST '/api/staff/shifts' $shiftInput $owner;Check ($shift.Status-eq200) 'owner assigns future shift'
  Check ((Call POST '/api/staff/shifts' $shiftInput $owner).Status-eq200) 'shift retry idempotent'
  $overlap=@{}+$shiftInput;$overlap.requestId=[guid]::NewGuid().ToString();Check ((Call POST '/api/staff/shifts' $overlap $owner).Status-eq409) 'overlapping shifts rejected'
  Check (@((Call GET '/api/staff/shifts' $null $employee).Data).Count-eq1) 'employee sees own assigned shifts'
  $b=Book 9
  Check ((Call GET "/api/bookings/$($b.id)" $null $viewer).Status-eq404) 'employee outside assigned venue cannot read order'
  Check ((Call POST "/api/bookings/$($b.id)/onsite-payment" @{revision=$b.revision} $viewer).Status-eq404) 'wrong venue cannot collect'
  $receipt=Call POST "/api/bookings/$($b.id)/onsite-payment" @{revision=$b.revision} $employee
  Check ($receipt.Status-eq200-and$receipt.Data.paid) 'authorized employee records receipt'
  Check ((Call POST "/api/bookings/$($b.id)/onsite-payment" @{revision=$b.revision} $employee).Status-eq409) 'receipt cannot be duplicated'
  Check ((Call POST "/api/bookings/$($b.id)/attendance" @{revision=$receipt.Data.revision;state='checked_in'} $employee).Status-eq409) 'cannot check in days before playing time'
  $requested=Call POST "/api/bookings/$($b.id)/cancellation" @{requestId=[guid]::NewGuid().ToString();revision=$receipt.Data.revision;reason='Khách không thể tham gia đúng lịch'} $customer
  Check ($requested.Status-eq200) 'customer requests cancellation of employee collected order'
  $review=@{requestId=[guid]::NewGuid().ToString();revision=$requested.Data.revision;approve=$true;note='Đồng ý hủy theo chính sách'}
  Check ((Call POST "/api/bookings/$($b.id)/cancellation/review" $review $employee).Status-eq403) 'employee cannot approve cancellation'
  $approved=Call POST "/api/bookings/$($b.id)/cancellation/review" $review $owner;Check ($approved.Status-eq200) 'owner approves cancellation'
  $today=[DateTime]::UtcNow.AddHours(7).ToString('yyyy-MM-dd');$path="/api/reports/revenue?from=$today&to=$today&venue=$vid"
  $r=Call GET $path $null $employee;Check ($r.Status-eq200-and$r.Data.collected-eq120000-and$r.Data.net-eq120000-and$r.Data.pendingRefund-eq114000) 'pending refund does not reduce actual net receipts'
  $refund=@{requestId=[guid]::NewGuid().ToString();revision=$approved.Data.revision;method='cash';reference='Đã giao tiền trực tiếp cho khách'}
  Check ((Call POST "/api/bookings/$($b.id)/refund" $refund $employee).Status-eq200) 'authorized employee records owner approved refund'
  Check ((Call POST "/api/bookings/$($b.id)/refund" $refund $employee).Status-eq200) 'refund retry recorded once'
  $r=Call GET $path $null $owner;Check ($r.Status-eq200-and$r.Data.refunded-eq114000-and$r.Data.net-eq6000-and$r.Data.pendingRefund-eq0-and$r.Data.rows.Count-eq2) 'report reconciles exact receipt and refund once'
  Check ($r.Data.rows[0].actorName-eq$staffInput.name-and$r.Data.csv.Contains('Người ghi nhận')) 'report includes audit actor and CSV'
  Check ((Call GET $path $null $viewer).Status-eq403) 'viewer cannot access reports'
  Check ((Call GET $path $null $other).Status-eq403-or(Call GET $path $null $other).Status-eq404) 'wrong owner cannot read revenue'
  $n=Book 10
  $revoked=Change @('schedule');Check ($revoked.Status-eq200) 'owner revokes monetary permissions'
  Check ((Call POST "/api/bookings/$($n.id)/onsite-payment" @{revision=$n.revision} $employee).Status-eq403) 'existing token cannot use revoked receipt permission'
  Check ((Call POST "/api/bookings/$($n.id)/attendance" @{revision=$n.revision;state='absent'} $employee).Status-eq403) 'existing token cannot use revoked attendance permission'
  Check ((Call GET $path $null $employee).Status-eq403) 'existing token cannot use revoked reports permission'
  $stale=@{}+$staffInput;$stale.Remove('password');$stale.revision=$created.Data.revision;Check ((Call PUT "/api/owner/employees/$sid" $stale $owner).Status-eq409) 'stale staff edit rejected'
  $null=Change @('schedule','attendance','onsite','refund','reports')
  if($AttendanceFixture){
    $checkin=Book 11;$id=[guid]$checkin.id;$venueSafe=[guid]$venueInput.requestId
    # Only this script's isolated test booking is moved into the current clock window.
    $query="SET NOCOUNT ON; UPDATE b SET [Date]=CONVERT(date,SWITCHOFFSET(SYSDATETIMEOFFSET(),'+07:00')),StartHour=DATEPART(hour,SWITCHOFFSET(SYSDATETIMEOFFSET(),'+07:00')),Hours=1 FROM Bookings b JOIN Courts c ON c.Id=b.CourtId JOIN Venues v ON v.Id=c.VenueId WHERE b.Id='$id' AND v.Name LIKE N'Kiểm thử nhân viên API %' AND v.OwnerId=(SELECT Id FROM Users WHERE Identifier='owner@nvh.demo'); IF @@ROWCOUNT<>1 THROW 51010,'Invalid test fixture',1;"
    $null=sqlcmd -S $SqlServer -E -C -I -d SportMatchDb -Q $query -b;if($LASTEXITCODE-ne0){throw 'SQL fixture failed'}
    $checkin=(Call GET "/api/bookings/$id" $null $employee).Data
    Check ((Call POST "/api/bookings/$id/attendance" @{revision=$checkin.revision;state='checked_in'} $employee).Status-eq409) 'unpaid booking cannot check in'
    $checkin=(Call POST "/api/bookings/$id/onsite-payment" @{revision=$checkin.revision} $employee).Data
    $done=Call POST "/api/bookings/$id/attendance" @{revision=$checkin.revision;state='checked_in'} $employee
    Check ($done.Status-eq200-and$done.Data.attendance-eq'checked_in') 'paid booking checks in inside actual time window'
    Check (!$done.Data.canRequestCancellation) 'checked in booking cannot request cancellation'
    Check ((Call POST "/api/bookings/$id/attendance" @{revision=$done.Data.revision;state='completed'} $employee).Status-eq409) 'cannot complete before playing time ends'
    $pastQuery="SET NOCOUNT ON; UPDATE b SET [Date]=CONVERT(date,DATEADD(hour,-2,SWITCHOFFSET(SYSDATETIMEOFFSET(),'+07:00'))),StartHour=DATEPART(hour,DATEADD(hour,-2,SWITCHOFFSET(SYSDATETIMEOFFSET(),'+07:00'))),PaidAt=DATEADD(day,-1,PaidAt) FROM Bookings b JOIN Courts c ON c.Id=b.CourtId JOIN Venues v ON v.Id=c.VenueId WHERE b.Id='$id' AND v.Name LIKE N'Kiểm thử nhân viên API %'; IF @@ROWCOUNT<>1 THROW 51010,'Invalid test fixture',1;"
    $null=sqlcmd -S $SqlServer -E -C -I -d SportMatchDb -Q $pastQuery -b;if($LASTEXITCODE-ne0){throw 'SQL fixture failed'}
    $done=(Call GET "/api/bookings/$id" $null $employee).Data
    $completed=Call POST "/api/bookings/$id/attendance" @{revision=$done.revision;state='completed'} $employee
    Check ($completed.Status-eq200-and$completed.Data.attendance-eq'completed') 'checked in booking completes after playing time'
    $r=Call GET $path $null $owner
    Check ($r.Data.net-eq6000-and$r.Data.rows.Count-eq2) 'report uses receipt date rather than playing date'
  }
  Check ((Call DELETE "/api/staff/shifts/$($shift.Data.id)?revision=stale" $null $owner).Status-eq409) 'stale shift cancellation rejected'
  Check ((Call DELETE "/api/staff/shifts/$($shift.Data.id)?revision=$([uri]::EscapeDataString($shift.Data.revision))" $null $owner).Status-eq200) 'owner cancels future shift preserving history'
  $disabled=Change @('schedule') $false;Check ($disabled.Status-eq200) 'owner deactivates employee'
  Check ((Call GET '/api/auth/me' $null $employee).Status-eq401) 'deactivated employee token invalidated'
  $null=Change @('schedule') $true;Check ((Call GET '/api/auth/me' $null $employee).Status-eq401) 'reactivation does not revive old token'
  $employee=Login $phone;$null=Change @('schedule') $true 'NewDemo1234'
  Check ((Call GET '/api/auth/me' $null $employee).Status-eq401) 'password reset invalidates previous token'
  Check ((Call POST '/api/auth/login' @{identifier=$phone;password='NewDemo1234'}).Status-eq200) 'new password permits login'
}finally{
  if(Staff){$null=Change @('schedule') $false}
  if($vid){$current=((Call GET '/api/owner/venues' $null $owner).Data|Where-Object id -eq $vid);$close=@{}+$venueInput;$close.active=$false;$close.revision=$current.revision;$null=Call PUT "/api/owner/venues/$vid" $close $owner}
}
Write-Output "Completed $script:checks staff/permission/revenue SQL API checks. Test venue and employee retained inactive."
