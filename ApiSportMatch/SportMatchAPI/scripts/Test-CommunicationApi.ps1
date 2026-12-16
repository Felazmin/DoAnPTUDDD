param([string]$BaseUrl='http://localhost:5007',[string]$SqlServer='lpc:(local)',[string]$Database='SportMatchDb')
$ErrorActionPreference='Stop'
$client=[Net.Http.HttpClient]::new();$client.Timeout=[TimeSpan]::FromSeconds(45)
$checks=0;$owned=[Collections.Generic.List[string]]::new();$fileIds=[Collections.Generic.List[string]]::new()
function Id {$v=[guid]::NewGuid().ToString();$owned.Add($v);return $v}
function Assert($value,$label){if(!$value){throw "FAIL $label"};$script:checks++;Write-Host "PASS $label"}
function Decode($r){$raw=$r.Content.ReadAsStringAsync().GetAwaiter().GetResult();$json=$null;try{$json=$raw|ConvertFrom-Json}catch{};@{code=[int]$r.StatusCode;json=$json}}
function Req($method,$path,$token,$body=$null){$r=[Net.Http.HttpRequestMessage]::new([Net.Http.HttpMethod]::new($method),"$BaseUrl$path");if($token){$r.Headers.Authorization=[Net.Http.Headers.AuthenticationHeaderValue]::new('Bearer',$token)};if($null-ne$body){$r.Content=[Net.Http.StringContent]::new(($body|ConvertTo-Json -Compress -Depth 12),[Text.Encoding]::UTF8,'application/json')};$r}
function Call($method,$path,$token='',$body=$null){Decode ($client.SendAsync((Req $method $path $token $body)).GetAwaiter().GetResult())}
function Good($method,$path,$token='',$body=$null){$r=Call $method $path $token $body;if($r.code-ne200){throw "HTTP $($r.code) $method $path"};$r.json}
function Login($identifier){for($i=0;$i-lt6;$i++){$r=Call POST '/api/auth/login' '' @{identifier=$identifier;password='Demo1234'};if($r.code-eq200){return $r.json.accessToken};if($r.code-ne429){throw "Login HTTP $($r.code)"};Start-Sleep -Seconds 12};throw 'Login rate limited'}
function Upload($conversation,$token,$requestId,[byte[]]$bytes,$name='voice.wav',$mime='application/octet-stream'){
 for($i=0;$i-lt7;$i++){
  $r=Req POST "/api/communication/conversations/$conversation/files" $token;$form=[Net.Http.MultipartFormDataContent]::new();$form.Add([Net.Http.StringContent]::new($requestId),'requestId');$part=[Net.Http.ByteArrayContent]::new($bytes);$part.Headers.ContentType=[Net.Http.Headers.MediaTypeHeaderValue]::new($mime);$form.Add($part,'file',$name);$r.Content=$form;$result=Decode ($client.SendAsync($r).GetAwaiter().GetResult());if($result.code-ne429){return $result};Start-Sleep -Seconds 12
 };throw 'Upload rate limited'
}
function Wav([int]$ms=500,[int]$rate=8000){$data=[byte[]]::new([int]($rate*2*$ms/1000));$m=[IO.MemoryStream]::new();$w=[IO.BinaryWriter]::new($m);$w.Write([Text.Encoding]::ASCII.GetBytes('RIFF'));$w.Write([uint32](36+$data.Length));$w.Write([Text.Encoding]::ASCII.GetBytes('WAVEfmt '));$w.Write([uint32]16);$w.Write([uint16]1);$w.Write([uint16]1);$w.Write([uint32]$rate);$w.Write([uint32]($rate*2));$w.Write([uint16]2);$w.Write([uint16]16);$w.Write([Text.Encoding]::ASCII.GetBytes('data'));$w.Write([uint32]$data.Length);$w.Write($data);,$m.ToArray()}
function Sql($query){$out=sqlcmd -S $SqlServer -E -C -I -d $Database -h -1 -W -b -Q "SET NOCOUNT ON; $query";if($LASTEXITCODE-ne0){throw 'SQL assertion failed'};($out-join '').Trim()}
$prefix='/api/communication'
try{
 $a=Login 'demo@nvh.vn';$b=Login 'minhphat@nvh.demo';$outsider=Login 'owner@nvh.demo'
 $aid=(Good GET '/api/auth/me' $a).id;$bid=(Good GET '/api/auth/me' $b).id;$oid=(Good GET '/api/auth/me' $outsider).id
 $dir=Good GET "$prefix/users?search=Le%20Minh%20Phat" $a
 Assert (@($dir.items|Where-Object id -eq $bid).Count-eq1) 'accent-insensitive real-user directory'
 Assert (($dir|ConvertTo-Json -Depth 8)-notmatch '"(email|phone|identifier|passwordHash)"') 'directory excludes contacts and credentials'
 Assert ((Call GET "$prefix/users").code-eq401) 'directory requires authentication'
 $request=Id;$c=Good POST "$prefix/conversations" $a @{requestId=$request;peerId=$bid};$cid=$c.id
 Assert ((Good POST "$prefix/conversations" $b @{requestId=(Id);peerId=$aid}).id-eq$cid) 'reversed unordered pair returns single conversation'
 Assert ((Good POST "$prefix/conversations" $a @{requestId=$request;peerId=$bid}).id-eq$cid) 'conversation UUID replay stable'
 Assert ((Call GET "$prefix/conversations/$cid" $outsider).code-eq404) 'third actor cannot inspect conversation'
 $r1=Req POST "$prefix/conversations" $a @{requestId=(Id);peerId=$bid};$r2=Req POST "$prefix/conversations" $b @{requestId=(Id);peerId=$aid}
 $t1=$client.SendAsync($r1);$t2=$client.SendAsync($r2);$d1=Decode ($t1.GetAwaiter().GetResult());$d2=Decode ($t2.GetAwaiter().GetResult())
 Assert ($d1.code-eq200-and$d2.code-eq200-and$d1.json.id-eq$d2.json.id) 'SQL concurrent pair requests converge'
 $mid=Id;$payload=@{requestId=$mid;text='[Kiểm thử] Tin nhắn trước mốc đã xem.';attachmentId=$null};$m=Good POST "$prefix/conversations/$cid/messages" $a $payload
 Assert ((Good POST "$prefix/conversations/$cid/messages" $a $payload).sequence-eq$m.sequence) 'message UUID retry inserts once'
 Assert ((Call POST "$prefix/conversations/$cid/messages" $a @{requestId=$mid;text='changed';attachmentId=$null}).code-eq409) 'UUID payload change rejected'
 Assert ((Sql "SELECT CASE WHEN ReadAt IS NULL THEN 1 ELSE 0 END FROM DirectMessage WHERE Id='$mid'")-eq'1') 'sending and listing never produce false read receipt'
 $snapshot=Good GET "$prefix/conversations" $b
 $m2=Good POST "$prefix/conversations/$cid/messages" $a @{requestId=(Id);text='[Kiểm thử] Tin nhắn mới sau mốc.';attachmentId=$null}
 $null=Good POST "$prefix/conversations/read-all" $b @{requestId=(Id);throughSequence=$snapshot.throughSequence}
 Assert ((Sql "SELECT CASE WHEN ReadAt IS NULL THEN 1 ELSE 0 END FROM DirectMessage WHERE Id='$($m2.id)'")-eq'1') 'read-all snapshot preserves later message unread'
 Assert ((Call POST "$prefix/conversations/$cid/read" $b @{requestId=(Id);throughSequence=($m2.sequence+999999)}).code-eq400) 'future read watermark rejected'
 $r1=Req POST "$prefix/conversations/$cid/read" $b @{requestId=(Id);throughSequence=$m2.sequence};$r2=Req POST "$prefix/conversations/$cid/messages" $a @{requestId=(Id);text='[Kiểm thử] Tin nhắn đồng thời với xác nhận đọc.';attachmentId=$null};$t1=$client.SendAsync($r1);$t2=$client.SendAsync($r2);$d1=Decode ($t1.GetAwaiter().GetResult());$d2=Decode ($t2.GetAwaiter().GetResult());Assert ($d1.code-eq200-and$d2.code-eq200) 'concurrent send and watermark read commit successfully'
 Assert ((Sql "SELECT CASE WHEN ReadAt IS NULL THEN 1 ELSE 0 END FROM DirectMessage WHERE Id='$($d2.json.id)'")-eq'1') 'concurrent message remains unread beyond watermark'
 $valid=Wav 500 8000;$fid=Id;$fileIds.Add($fid);$u=Upload $cid $a $fid $valid
 Assert ($u.code-eq200-and$u.json.kind-eq'voice'-and$u.json.voiceMillis-eq500) 'server derives strict PCM16 mono voice and duration'
 Assert ((Upload $cid $a $fid $valid).code-eq200) 'identical upload UUID replay stable'
 Assert ((Call GET "$prefix/files/$fid" $b).code-eq404) 'unsent draft private even from intended receiver'
 $null=Good POST "$prefix/conversations/$cid/messages" $a @{requestId=(Id);text='';attachmentId=$fid}
 Assert ((Call GET "$prefix/files/$fid" $b).code-eq200-and(Call GET "$prefix/files/$fid" $outsider).code-eq404) 'sent media accessible only to participants'
 Assert ((Call POST "$prefix/conversations/$cid/messages" $a @{requestId=(Id);text='';attachmentId=$fid}).code-eq404) 'attachment cannot be reused to bypass per-user quota'
 $c2=Good POST "$prefix/conversations" $a @{requestId=(Id);peerId=$oid};Assert ((Call POST "$prefix/conversations/$($c2.id)/messages" $a @{requestId=(Id);text='';attachmentId=$fid}).code-eq404) 'cross-thread attachment forgery rejected'
 $bad=[byte[]]$valid.Clone();[BitConverter]::GetBytes([uint32]::MaxValue).CopyTo($bad,16)
 Assert ((Upload $cid $a (Id) $bad).code-eq400) 'huge unsigned WAV chunk returns 400 rather than overflow 500'
 Assert ((Upload $cid $a (Id) ([byte[]]$valid[0..100])).code-eq400) 'truncated WAV returns 400'
 $bad=[byte[]]$valid.Clone();$bad[22]=2;Assert ((Upload $cid $a (Id) $bad).code-eq400) 'stereo WAV rejected'
 $bad=[byte[]]$valid.Clone();$bad[34]=8;Assert ((Upload $cid $a (Id) $bad).code-eq400) 'PCM8 WAV rejected'
 Assert ((Upload $cid $a (Id) (Wav 499)).code-eq400) 'voice below 500ms rejected'
 Assert ((Upload $cid $a (Id) (Wav 21001)).code-eq400) 'voice above 21000ms rejected'
 Assert ((Upload $cid $a (Id) ([byte[]]::new(700001))).code-eq400) 'voice exceeds 700000 bytes rejected'
 $many=[IO.MemoryStream]::new();$writer=[IO.BinaryWriter]::new($many);$writer.Write([Text.Encoding]::ASCII.GetBytes('RIFF'));$writer.Write([uint32]0);$writer.Write([Text.Encoding]::ASCII.GetBytes('WAVE'));for($j=0;$j-lt31;$j++){$writer.Write([Text.Encoding]::ASCII.GetBytes('JUNK'));$writer.Write([uint32]0)};$writer.Write([byte[]]$valid[12..($valid.Length-1)]);$bad=$many.ToArray();[BitConverter]::GetBytes([uint32]($bad.Length-8)).CopyTo($bad,4);Assert ((Upload $cid $a (Id) $bad).code-eq400) 'WAV with more than 32 chunks rejected'
 $v21=Id;$fileIds.Add($v21);Assert ((Upload $cid $a $v21 (Wav 21000)).code-eq200) 'voice exactly 21000ms accepted'
 $bad=[byte[]]$valid.Clone();$bad[20]=3;Assert ((Upload $cid $a (Id) $bad).code-eq400) 'float WAV rejected'
 $bad=[byte[]]$valid.Clone();[BitConverter]::GetBytes([uint32]96000).CopyTo($bad,24);Assert ((Upload $cid $a (Id) $bad).code-eq400) 'out-of-range WAV frequency rejected'
 $png=[Convert]::FromBase64String('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=')
 $imageId=Id;$fileIds.Add($imageId);$im=Upload $cid $a $imageId $png 'pixel.png' 'audio/wav';Assert ($im.code-eq200-and$im.json.kind-eq'image') 'image kind derives from bytes despite forged ContentType'
 $avatar=Good GET '/api/media/avatar' $a;$form=[Net.Http.MultipartFormDataContent]::new();$form.Add([Net.Http.StringContent]::new($imageId),'requestId');$form.Add([Net.Http.StringContent]::new($avatar.targetRevision),'revision');$form.Add([Net.Http.ByteArrayContent]::new($png),'file','pixel.png');$req=Req POST '/api/media/avatar' $a;$req.Content=$form;$collision=Decode ($client.SendAsync($req).GetAwaiter().GetResult());Assert ($collision.code-eq409) 'legacy avatar upload cannot claim ChatFile UUID'
 Assert ((Call GET "$prefix/files/$imageId" $a).code-eq200) 'cross-kind collision leaves original private media intact'
 $pref=Good GET "$prefix/preferences" $a;$saved=Good PUT "$prefix/preferences" $a @{requestId=(Id);enabled=$pref.enabled;minutes=$pref.minutes;revision=$pref.revision};Assert ((Call PUT "$prefix/preferences" $a @{requestId=(Id);enabled=$true;minutes=10;revision=$saved.revision}).code-eq400) 'preferences reject unsupported reminder interval'
 $osm=(Get-Content (Join-Path $PSScriptRoot '../Data/FavoriteVenueIds.json') -Raw|ConvertFrom-Json).ids[0];$null=Good POST "$prefix/favorites" $a @{requestId=(Id);venueId=$osm;favorite=$true};Assert (@((Good GET "$prefix/favorites" $a).items|Where-Object venueId -eq $osm).Count-eq1) 'known OSM favorite durable';$null=Good POST "$prefix/favorites" $a @{requestId=(Id);venueId=$osm;favorite=$false};Assert ((Call POST "$prefix/favorites" $a @{requestId=(Id);venueId='osm-forged-999';favorite=$true}).code-eq404) 'forged OSM ID rejected'
 Write-Host "Communication API: $checks checks passed."
}finally{
 # Only UUIDs allocated by this run are removed. Never delete shared physical media after uncertain commits.
 if($owned.Count){$ids=($owned|ForEach-Object{"'$_'"})-join',';$null=Sql "DELETE FROM UserNotice WHERE EventKey IN (SELECT 'chat:'+CONVERT(varchar(36),Id) FROM DirectMessage WHERE Id IN ($ids)); DELETE FROM DirectMessage WHERE Id IN ($ids); DELETE FROM ChatFile WHERE Id IN ($ids); DELETE FROM CommunicationAction WHERE Id IN ($ids); DELETE FROM DirectConversation WHERE Id IN ($ids) AND NOT EXISTS (SELECT 1 FROM DirectMessage m WHERE m.ConversationId=DirectConversation.Id) AND NOT EXISTS (SELECT 1 FROM ChatFile f WHERE f.ConversationId=DirectConversation.Id);"}
 $client.Dispose()
}

