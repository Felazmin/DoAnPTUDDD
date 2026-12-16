param([string]$BaseUrl='http://localhost:5006',[switch]$ClockFixture)
$ErrorActionPreference='Stop';$script:checks=0;$vid=$null;$employeeId=$null
function Check($ok,$label){if(!$ok){throw "FAIL $label"};$script:checks++;Write-Output "PASS $label"}
function Call($method,$path,$body=$null,$token=''){
 $p=@{Method=$method;Uri="$BaseUrl$path";SkipHttpErrorCheck=$true;TimeoutSec=30};if($token){$p.Headers=@{Authorization="Bearer $token"}};if($null-ne$body){$p.Body=$body|ConvertTo-Json -Depth 10 -Compress;$p.ContentType='application/json; charset=utf-8'}
 for($i=0;$i-lt4;$i++){$r=Invoke-WebRequest @p;if([int]$r.StatusCode-ne429){break};Write-Output 'Waiting for fixture rate window...'|Out-Host;Start-Sleep -Seconds 22}
 $d=$null;if($r.Content){try{$d=$r.Content|ConvertFrom-Json}catch{}};@{Status=[int]$r.StatusCode;Data=$d}
}
function Login($id){$r=Call POST '/api/auth/login' @{identifier=$id;password='Demo1234'};if($r.Status-ne200){throw 'Fixture login failed'};$r.Data.accessToken}
function Shift($sid){(Call GET '/api/staff/shifts' $null $owner).Data|Where-Object id -eq $sid}
function Person{(Call GET '/api/owner/employees' $null $owner).Data|Where-Object id -eq $employeeId}
function Assign($day,$hour=8,$hours=2){$r=Call POST '/api/staff/shifts' @{requestId=[guid]::NewGuid().ToString();userId=$employeeId;venueId=$vid;start="${day}T$($hour.ToString('00')):00:00+07:00";hours=$hours;note='Ca dữ liệu kiểm thử đổi ca'} $owner;if($r.Status-ne200){throw "Assign fixture failed $($r.Status)"};$r.Data}
function RequestBody($s,$day,$hour=10){@{requestId=[guid]::NewGuid().ToString();revision=$s.revision;start="${day}T$($hour.ToString('00')):00:00+07:00";hours=2;reason='Xin điều chỉnh thời gian ca làm'}}
function DecisionBody($r,$approve=$true){@{requestId=[guid]::NewGuid().ToString();revision=$r.revision;approve=$approve;note='Đã kiểm tra lịch và quyền phân công'}}
function Change($s,$body){Call POST "/api/staff/shifts/$($s.id)/change" $body $employee}
try{
 $owner=Login 'owner@nvh.demo';$other=Login 'other-owner@nvh.demo';$customer=Login 'demo@nvh.vn';$outsider=Login '0909000002'
 $venueInput=@{requestId=[guid]::NewGuid().ToString();name='Kiểm thử nhân sự nâng cao API';address='Dữ liệu kiểm thử ca làm, TP.HCM';sport='Cầu lông';phone='0901234567';openHour=0;closeHour=24;active=$true}
 $v=Call POST '/api/owner/venues' $venueInput $owner;$vid=$v.Data.id
 $employeeId=[guid]::NewGuid().ToString();$phone='09'+(Get-Random -Minimum 10000000 -Maximum 99999999)
 $personInput=@{requestId=$employeeId;name='Nhân viên kiểm thử ca API';phone=$phone;position='Kiểm thử nhân sự';active=$true;permissions=@('schedule');venueIds=@($vid);password='Demo1234'}
 $person=Call POST '/api/owner/employees' $personInput $owner;if($person.Status-ne200){throw 'Employee fixture failed'};$employee=Login $phone
 $today=[DateTimeOffset]::UtcNow.ToOffset([TimeSpan]::FromHours(7)).Date;$d1=$today.AddDays(1).ToString('yyyy-MM-dd');$d2=$today.AddDays(2).ToString('yyyy-MM-dd');$d3=$today.AddDays(3).ToString('yyyy-MM-dd');$d4=$today.AddDays(4).ToString('yyyy-MM-dd')
 $s=Assign $d1;$body=RequestBody $s $d2
 Check ((Call GET '/api/staff/shift-changes' $null $customer).Status-eq403) 'customer cannot read HR requests'
 Check ((Call POST "/api/staff/shifts/$($s.id)/change" $body $owner).Status-eq403) 'owner cannot impersonate employee request'
 Check ((Call POST "/api/staff/shifts/$($s.id)/change" $body $outsider).Status-eq404) 'employee cannot change another employee shift'
 $bad=@{}+$body;$bad.reason='abc';Check ((Change $s $bad).Status-eq400) 'short reason rejected'
 $bad=@{}+$body;$bad.hours=13;Check ((Change $s $bad).Status-eq400) 'invalid duration rejected'
 $bad=@{}+$body;$bad.revision='stale';Check ((Change $s $bad).Status-eq409) 'stale shift revision rejected'
 $bad=@{}+$body;$bad.start=$s.start;$bad.hours=$s.hours;Check ((Change $s $bad).Status-eq400) 'unchanged schedule rejected'
 $r=Change $s $body;Check ($r.Status-eq200-and$r.Data.state-eq'pending') 'employee submits pending change request'
 Check ((Shift $s.id).start-eq$s.start) 'pending proposal does not alter original shift'
 Check ((Change $s $body).Status-eq200) 'same employee request safely replays'
 $again=@{}+$body;$again.requestId=[guid]::NewGuid().ToString();Check ((Change $s $again).Status-eq409) 'only one pending request per shift'
 Check ((Call GET '/api/staff/shift-changes' $null $other).Data.total-eq0) 'other owner cannot see request'
 Check ((Call GET '/api/staff/shift-changes' $null $outsider).Data.total-eq0) 'other employee cannot see request'
 $decision=DecisionBody $r.Data
 Check ((Call POST "/api/staff/shift-changes/$($r.Data.id)/decision" $decision $employee).Status-eq403) 'employee cannot approve own request'
 Check ((Call POST "/api/staff/shift-changes/$($r.Data.id)/decision" $decision $other).Status-eq404) 'other owner cannot approve request'
 $approved=Call POST "/api/staff/shift-changes/$($r.Data.id)/decision" $decision $owner
 Check ($approved.Status-eq200-and$approved.Data.state-eq'approved') 'owner approves request'
 Check ((Shift $s.id).start-eq$body.start) 'approved schedule visible through shared shift API'
 Check ($approved.Data.originalStart-eq$s.start) 'history retains original scheduled time'
 Check ((Call POST "/api/staff/shift-changes/$($r.Data.id)/decision" $decision $owner).Status-eq200) 'same approval safely replays'
 Check ((Call POST "/api/staff/shift-changes/$($r.Data.id)/decision" (DecisionBody $r.Data $false) $owner).Status-eq409) 'stale competing decision cannot overwrite approval'
 $s=Shift $s.id;$reject=Change $s (RequestBody $s $d3);$null=Call POST "/api/staff/shift-changes/$($reject.Data.id)/decision" (DecisionBody $reject.Data $false) $owner
 Check ((Shift $s.id).start-eq$s.start) 'rejection preserves current shift'
 $withdraw=Change $s (RequestBody $s $d3);$w=@{requestId=[guid]::NewGuid().ToString();revision=$withdraw.Data.revision}
 Check ((Call POST "/api/staff/shift-changes/$($withdraw.Data.id)/withdraw" $w $employee).Status-eq200) 'employee withdraws own pending request'
 Check ((Call POST "/api/staff/shift-changes/$($withdraw.Data.id)/withdraw" $w $employee).Status-eq200) 'withdrawal safely replays'
 $race=Change $s (RequestBody $s $d3);$blocking=Assign $d3 10 2
 Check ((Call POST "/api/staff/shift-changes/$($race.Data.id)/decision" (DecisionBody $race.Data) $owner).Status-eq409) 'approval rechecks overlap created while pending'
 Check ((Shift $s.id).start-eq$s.start) 'overlap failure leaves original schedule unchanged'
 $null=Call POST "/api/staff/shift-changes/$($race.Data.id)/decision" (DecisionBody $race.Data $false) $owner
 $cancelRequest=Change $s (RequestBody $s $d4)
 Check ((Call DELETE "/api/staff/shifts/$($s.id)?revision=$([uri]::EscapeDataString($s.revision))" $null $owner).Status-eq200) 'owner cancels future original shift'
 $history=(Call GET '/api/staff/shift-changes' $null $owner).Data.items|Where-Object id -eq $cancelRequest.Data.id
 Check ($history.state-eq'withdrawn') 'cancelling shift closes its pending request'
 $s2=Assign $d4 8 2;$overlap=RequestBody $s2 $d3
 Check ((Change $s2 $overlap).Status-eq409) 'overlap rejected when request is first submitted'
 $two=@((RequestBody $s2 $d2 15),(RequestBody $s2 $d2 16))
 $send={param($url,$token,$body)$r=Invoke-WebRequest -Uri $url -Method POST -Headers @{Authorization="Bearer $token"} -Body $body -ContentType 'application/json; charset=utf-8' -SkipHttpErrorCheck -TimeoutSec 30;[int]$r.StatusCode}
 $jobs=@(Start-ThreadJob -ScriptBlock $send -ArgumentList "$BaseUrl/api/staff/shifts/$($s2.id)/change",$employee,($two[0]|ConvertTo-Json -Compress);Start-ThreadJob -ScriptBlock $send -ArgumentList "$BaseUrl/api/staff/shifts/$($s2.id)/change",$employee,($two[1]|ConvertTo-Json -Compress))
 $codes=@($jobs|Wait-Job|Receive-Job);$jobs|Remove-Job
 Check (@($codes|Where-Object{$_-eq200}).Count-eq1-and@($codes|Where-Object{$_-eq409}).Count-eq1) 'concurrent requests have exactly one winner'
 $win=(Call GET '/api/staff/shift-changes?state=pending' $null $owner).Data.items|Where-Object shiftId -eq $s2.id
 $null=Call POST "/api/staff/shift-changes/$($win.id)/decision" (DecisionBody $win $false) $owner
 Check ((Call GET '/api/staff/shift-changes?page=0' $null $owner).Status-eq400) 'invalid request page rejected'
 if($ClockFixture){
  $clock=Assign ($today.AddDays(5).ToString('yyyy-MM-dd')) 8 1;$sid=[guid]$clock.id;$uid=[guid]$employeeId
  function MoveClock($minutes){$null=sqlcmd -S DESKTOP-APOS0VF -E -C -d SportMatchDb -Q "SET NOCOUNT ON; UPDATE StaffShifts SET Start=DATEADD(minute,$minutes,SYSDATETIMEOFFSET()) WHERE Id='$sid' AND UserId='$uid';" -b;if($LASTEXITCODE-ne0){throw 'Clock fixture SQL failed'}}
  MoveClock 20;$clock=Shift $sid
  $clockInput=@{requestId=[guid]::NewGuid().ToString();revision=$clock.revision}
  $early=Call POST "/api/staff/shifts/$sid/clock/in" $clockInput $employee; Check ($early.Status-eq409) "employee cannot check in earlier than fifteen minutes (HTTP $($early.Status): $($early.Data.message))"
  Check ((Call POST "/api/staff/shifts/$sid/clock/in" $clockInput $owner).Status-eq403) 'owner cannot impersonate employee check-in'
  Check ((Call POST "/api/staff/shifts/$sid/clock/in" $clockInput $outsider).Status-eq404) 'another employee cannot check in this shift'
  MoveClock 10;$clock=Shift $sid;$clockInput.revision=$clock.revision
  Check ((Call POST "/api/staff/shifts/$sid/clock/out" $clockInput $employee).Status-eq409) 'cannot check out before checking in'
  $bad=@{}+$clockInput;$bad.revision='stale';Check ((Call POST "/api/staff/shifts/$sid/clock/in" $bad $employee).Status-eq409) 'check-in rejects stale revision'
  $clockInput.at='2000-01-01T00:00:00Z';$entered=Call POST "/api/staff/shifts/$sid/clock/in" $clockInput $employee
  Check ($entered.Status-eq200-and$entered.Data.state-eq'checked_in') 'employee with schedule permission can check in own shift'
  Check ([Math]::Abs(([DateTimeOffset]$entered.Data.checkedInAt-[DateTimeOffset]::UtcNow).TotalMinutes)-lt1) 'check-in uses server time rather than client at value'
  Check ((Call POST "/api/staff/shifts/$sid/clock/in" $clockInput $employee).Status-eq200) 'same clock-in request safely replays'
  Check ((Call DELETE "/api/staff/shifts/$sid`?revision=$([uri]::EscapeDataString($entered.Data.revision))" $null $owner).Status-eq409) 'checked-in shift cannot be cancelled even before start'
  Check ((Call POST "/api/staff/shifts/$sid/change" (RequestBody $entered.Data $d1) $employee).Status-eq409) 'checked-in shift cannot request reschedule'
  $out=@{requestId=[guid]::NewGuid().ToString();revision=$entered.Data.revision}
  Check ((Call POST "/api/staff/shifts/$sid/clock/out" $out $employee).Status-eq409) 'cannot check out before scheduled end'
  $null=sqlcmd -S DESKTOP-APOS0VF -E -C -d SportMatchDb -Q "SET NOCOUNT ON; UPDATE StaffShifts SET Start=DATEADD(hour,-2,SYSDATETIMEOFFSET()),CheckedInAt=DATEADD(hour,-2,SYSDATETIMEOFFSET()) WHERE Id='$sid' AND UserId='$uid';" -b
  $out.revision=(Shift $sid).revision;$finished=Call POST "/api/staff/shifts/$sid/clock/out" $out $employee
  Check ($finished.Status-eq200-and$finished.Data.state-eq'completed'-and$finished.Data.checkedOutAt) 'employee checks out after scheduled end'
  Check ((Call POST "/api/staff/shifts/$sid/clock/out" $out $employee).Status-eq200) 'same clock-out request safely replays'
  $out.requestId=[guid]::NewGuid().ToString();$out.revision=$finished.Data.revision
  Check ((Call POST "/api/staff/shifts/$sid/clock/out" $out $employee).Status-eq409) 'another request cannot replace recorded clock-out'
  $seen=(Call GET '/api/staff/shifts' $null $employee).Data|Where-Object id -eq $sid
  Check ($seen.checkedInAt-and$seen.checkedOutAt-and$seen.state-eq'completed') 'employee and owner read shared attendance result'
 }
}finally{
 if($employeeId){$p=Person;if($p){$close=@{}+$personInput;$close.Remove('password');$close.revision=$p.revision;$close.active=$false;$null=Call PUT "/api/owner/employees/$employeeId" $close $owner}}
 if($vid){$v=(Call GET '/api/owner/venues' $null $owner).Data|Where-Object id -eq $vid;$close=@{}+$venueInput;$close.revision=$v.revision;$close.active=$false;$null=Call PUT "/api/owner/venues/$vid" $close $owner}
}
Write-Output "Completed $script:checks shift-change/timeclock SQL/API checks. Isolated test employee and venue inactive."
