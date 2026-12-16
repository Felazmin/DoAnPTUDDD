param([string]$SqlServer='lpc:(local)',[string]$Database='SportMatchDb')
$ErrorActionPreference='Stop';$fixture=[guid]::NewGuid().ToString();$pref=$null
function Sql($query){$out=sqlcmd -S $SqlServer -E -C -I -d $Database -h -1 -W -b -Q "SET NOCOUNT ON; $query";if($LASTEXITCODE-ne0){throw 'Worker SQL fixture failed'};($out-join '').Trim()}
try{
 $staff=Sql "SELECT TOP(1) CONVERT(varchar(36),u.Id) FROM Users u JOIN StaffProfiles s ON s.UserId=u.Id WHERE u.Active=1 ORDER BY u.Id;"
 if(![guid]::TryParse($staff,[ref]([guid]::Empty))){throw 'Existing staff actor required'}
 $pref=Sql "SELECT CONCAT(CONVERT(int,ReminderEnabled),':',ReminderMinutes) FROM CommunicationPreference WHERE UserId='$staff';"
 $null=Sql "IF EXISTS(SELECT 1 FROM CommunicationPreference WHERE UserId='$staff') UPDATE CommunicationPreference SET ReminderEnabled=1,ReminderMinutes=15 WHERE UserId='$staff'; ELSE INSERT CommunicationPreference(UserId,ReminderEnabled,ReminderMinutes) VALUES('$staff',1,15); INSERT StaffShifts(Id,UserId,VenueId,Start,Hours,Cancelled,Note) SELECT '$fixture','$staff',VenueId,DATEADD(minute,10,SYSDATETIMEOFFSET()),1,0,N'[Kiểm thử worker độc lập]' FROM StaffVenues WHERE UserId='$staff' AND VenueId=(SELECT MIN(VenueId) FROM StaffVenues WHERE UserId='$staff');"
 # No GET/HTTP calls: only the live hosted worker can produce this notice.
 $seen=$false;for($attempt=0;$attempt-lt25;$attempt++){$count=Sql "SELECT COUNT(*) FROM UserNotice WHERE ReferenceId='$fixture' AND Kind='reminder.shift';";if($count-eq'1'){$seen=$true;break};Start-Sleep -Seconds 2}
 if(!$seen){throw 'FAIL live worker did not persist reminder within 50 seconds'}
 Write-Host 'PASS live hosted worker creates SQL reminder without any client GET'
 Start-Sleep -Seconds 22
 if((Sql "SELECT COUNT(*) FROM UserNotice WHERE ReferenceId='$fixture' AND Kind='reminder.shift';")-ne'1'){throw 'FAIL repeated worker pass duplicated reminder'}
 $null=Sql "UPDATE UserNotice SET DeletedAt=SYSDATETIMEOFFSET() WHERE ReferenceId='$fixture';"
 Start-Sleep -Seconds 22
 if((Sql "SELECT COUNT(*) FROM UserNotice WHERE ReferenceId='$fixture' AND DeletedAt IS NULL;")-ne'0'){throw 'FAIL deleted worker notice resurrected'}
 Write-Host 'PASS repeated worker polling keeps one event and preserves deleted tombstone'
}finally{
 if($staff){$restore=if($pref){$parts=$pref.Split(':');"UPDATE CommunicationPreference SET ReminderEnabled=$($parts[0]),ReminderMinutes=$($parts[1]) WHERE UserId='$staff';"}else{"DELETE FROM CommunicationPreference WHERE UserId='$staff';"};$null=Sql "DELETE FROM UserNotice WHERE ReferenceId='$fixture'; DELETE FROM StaffShifts WHERE Id='$fixture'; $restore"}
}
