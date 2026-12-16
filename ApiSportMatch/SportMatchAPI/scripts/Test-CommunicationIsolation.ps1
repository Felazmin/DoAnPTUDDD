param([string]$BaseUrl='http://localhost:5006')
$ErrorActionPreference='Stop';$script:checks=0;$created=@();$files=@();$closed=@{}
function InvokeCase($method,$path,$body=$null,$token=''){
 $p=@{Method=$method;Uri="$BaseUrl$path";SkipHttpErrorCheck=$true;TimeoutSec=45}
 if($token){$p.Headers=@{Authorization="Bearer $token"}}
 if($null-ne$body){$p.ContentType='application/json; charset=utf-8';$p.Body=$body|ConvertTo-Json -Depth 12 -Compress}
 for($i=0;$i-lt4;$i++){$r=Invoke-WebRequest @p;if([int]$r.StatusCode-ne429){break};Start-Sleep -Seconds 22}
 $data=$null;if($r.Content){try{$data=$r.Content|ConvertFrom-Json}catch{}}
 @{Status=[int]$r.StatusCode;Data=$data}
}
function NeedCase($r,$label){if($r.Status-notin@(200,201)){throw "$label HTTP $($r.Status), body withheld"};$r.Data}
function AssertCase($ok,$label){if(!$ok){throw "FAIL $label"};$script:checks++;Write-Output "PASS $label"}
function LoginCase($identifier){(NeedCase (InvokeCase POST '/api/auth/login' @{identifier=$identifier;password='Demo1234'}) 'login').accessToken}
function NewCaseActor($suffix){
 $id=[guid]::NewGuid().ToString();$email="communication.$id@example.demo"
 $recovery=[Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(20))
 $null=NeedCase (InvokeCase POST '/api/auth/register' @{requestId=$id;name="Kiểm thử liên lạc $suffix";identifier=$email;password='Demo1234';recoveryCode=$recovery;consent=$true}) 'register isolation actor'
 $token=LoginCase $email
 @{id=$id;token=$token}
}
function MessageCase($id,$text,$token,$attachment=$null,$request=$null){
 if(!$request){$request=[guid]::NewGuid().ToString()}
 $result=NeedCase (InvokeCase POST "/api/communication/conversations/$id/messages" @{requestId=$request;text=$text;attachmentId=$attachment} $token) 'send message'
 if($result.message-and$result.message.id){$result.message}else{$result}
}
function DisableCase($actor,$admin){
 $me=NeedCase (InvokeCase GET '/api/auth/me' $null $actor.token) 'fresh actor revision'
 $r=InvokeCase POST "/api/admin/users/$($actor.id)/status" @{requestId=[guid]::NewGuid().ToString();revision=$me.revision;active=$false;reason='Kết thúc tài khoản kiểm thử liên lạc riêng biệt';password='Demo1234'} $admin
 $null=NeedCase $r 'deactivate isolation actor';$script:closed[$actor.id]=$true
}
try{
 $admin=LoginCase 'admin@nvh.demo';$outsider=LoginCase 'owner@nvh.demo'
 $a=NewCaseActor 'A';$created+=,$a;$b=NewCaseActor 'B';$created+=,$b
 $start=@{requestId=[guid]::NewGuid().ToString();peerId=$b.id}
 $con=NeedCase (InvokeCase POST '/api/communication/conversations' $start $a.token) 'create direct conversation'
 $reverse=NeedCase (InvokeCase POST '/api/communication/conversations' @{requestId=[guid]::NewGuid().ToString();peerId=$a.id} $b.token) 'receiver opens direct conversation'
 AssertCase ($con.id-eq$reverse.id) 'both accounts share exactly one direct conversation'
 $cid=$con.id
 AssertCase ((InvokeCase GET "/api/communication/conversations/$cid/messages" $null $outsider).Status-in@(403,404)) 'outsider cannot read conversation'
 AssertCase ((InvokeCase GET "/api/communication/conversations/$cid/messages").Status-eq401) 'anonymous cannot read conversation'
 $req=[guid]::NewGuid().ToString();$one=MessageCase $cid '[Kiểm thử] Tin nhắn thứ nhất.' $a.token $null $req
 $again=MessageCase $cid '[Kiểm thử] Tin nhắn thứ nhất.' $a.token $null $req
 AssertCase ($one.id-eq$again.id-and$one.sequence-eq$again.sequence) 'same message request replays without duplicate sequence'
 AssertCase ((InvokeCase POST "/api/communication/conversations/$cid/messages" @{requestId=$req;text='Nội dung khác với cùng mã';attachmentId=$null} $a.token).Status-eq409) 'changed message replay conflicts'
 $incoming=NeedCase (InvokeCase GET "/api/communication/conversations/$cid/messages?limit=50" $null $b.token) 'receiver message page'
 AssertCase (@($incoming.items|Where-Object id -eq $one.id).Count-eq1) 'receiver sees sender committed message'
 $null=NeedCase (InvokeCase POST "/api/communication/conversations/$cid/read" @{requestId=[guid]::NewGuid().ToString();throughSequence=$one.sequence} $b.token) 'read first message'
 $receipt=NeedCase (InvokeCase GET "/api/communication/conversations/$cid" $null $a.token) 'sender read receipt'
 AssertCase ($receipt.peerReadThrough-ge$one.sequence) 'peer read receipt comes from receiver watermark'
 $snapshot=NeedCase (InvokeCase GET '/api/communication/conversations' $null $b.token) 'receiver chat snapshot'
 $two=MessageCase $cid '[Kiểm thử] Tin nhắn thứ hai đến sau snapshot.' $a.token
 $null=NeedCase (InvokeCase POST '/api/communication/conversations/read-all' @{requestId=[guid]::NewGuid().ToString();throughSequence=$snapshot.throughSequence} $b.token) 'mark previous chat snapshot read'
 $unread=NeedCase (InvokeCase GET "/api/communication/conversations/$cid" $null $b.token) 'unread after old snapshot'
 AssertCase ($unread.unread-ge1-and$unread.readThrough-lt$two.sequence) 'read-all does not swallow a message arriving after snapshot'
 AssertCase ((InvokeCase POST "/api/communication/conversations/$cid/read" @{requestId=[guid]::NewGuid().ToString();throughSequence=[long]::MaxValue} $b.token).Status-in@(400,409)) 'future chat watermark rejected'

 $path=Join-Path $PSScriptRoot "../.tmp/communication-$([guid]::NewGuid().ToString('N')).png";$files+=,$path
 [IO.File]::WriteAllBytes($path,[Convert]::FromBase64String('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII='))
 $upload=Invoke-WebRequest -Method POST -Uri "$BaseUrl/api/communication/conversations/$cid/files" -Headers @{Authorization="Bearer $($a.token)"} -Form @{requestId=[guid]::NewGuid().ToString();file=(Get-Item -LiteralPath $path)} -SkipHttpErrorCheck
 AssertCase ([int]$upload.StatusCode-in@(200,201)) 'valid PNG uploaded as private draft'
 $file=$upload.Content|ConvertFrom-Json
 AssertCase ((InvokeCase GET "/api/communication/files/$($file.id)" $null $b.token).Status-eq404) 'recipient cannot fetch unsent image draft'
 AssertCase ((InvokeCase GET "/api/communication/files/$($file.id)" $null $outsider).Status-in@(403,404)) 'outsider cannot fetch private image'
 $image=MessageCase $cid '' $a.token $file.id
 AssertCase ($image.kind-eq'image') 'sending attachment creates an image message'
 AssertCase ((InvokeCase GET "/api/communication/files/$($file.id)" $null $b.token).Status-eq200) 'recipient can read attachment only after send commits'

 $osm='osm-way-112337549'
 $fav=@{requestId=[guid]::NewGuid().ToString();venueId=$osm;favorite=$true}
 $null=NeedCase (InvokeCase POST '/api/communication/favorites' $fav $a.token) 'favorite OSM venue'
 $list=NeedCase (InvokeCase GET '/api/communication/favorites' $null $a.token) 'favorite list'
 AssertCase (@($list.items|Where-Object venueId -eq $osm).Count-eq1) 'known OSM venue favorite persists on server'
 $otherFavorites=NeedCase (InvokeCase GET "/api/communication/favorites?userId=$($a.id)" $null $b.token) 'other actor favorites'
 AssertCase (@($otherFavorites.items|Where-Object venueId -eq $osm).Count-eq0) 'forged owner query never exposes another account favorites'
 $null=NeedCase (InvokeCase POST '/api/communication/favorites' $fav $a.token) 'favorite replay'
 $list=NeedCase (InvokeCase GET '/api/communication/favorites' $null $a.token) 'favorite after replay'
 AssertCase (@($list.items|Where-Object venueId -eq $osm).Count-eq1) 'favorite replay never toggles off or duplicates'
 AssertCase ((InvokeCase POST '/api/communication/favorites' @{requestId=[guid]::NewGuid().ToString();venueId='osm-way-99999999999999999';favorite=$true} $a.token).Status-in@(400,404)) 'unknown venue key cannot become an invented catalog item'
 foreach($key in @('cong-thuong','cong-thuong-api')){$null=NeedCase (InvokeCase POST '/api/communication/favorites' @{requestId=[guid]::NewGuid().ToString();venueId=$key;favorite=$true} $a.token) 'canonical main venue favorite'}
 $list=NeedCase (InvokeCase GET '/api/communication/favorites' $null $a.token) 'canonical favorites'
 AssertCase (@($list.items|Where-Object venueId -eq 'cong-thuong-api').Count-eq1) 'main venue alias and server ID share one favorite'

 $prefs=NeedCase (InvokeCase GET '/api/communication/preferences' $null $a.token) 'preferences'
 $pbody=@{requestId=[guid]::NewGuid().ToString();revision=$prefs.revision;enabled=$true;minutes=15}
 $saved=NeedCase (InvokeCase PUT '/api/communication/preferences' $pbody $a.token) 'save reminder preferences'
 AssertCase ($saved.enabled-and$saved.minutes-eq15) 'reminder preferences persist in account'
 $bprefs=NeedCase (InvokeCase GET '/api/communication/preferences' $null $b.token) 'receiver preferences'
 AssertCase (!$bprefs.enabled) 'reminder preferences isolated between accounts'

 $notices=NeedCase (InvokeCase GET '/api/communication/notices' $null $b.token) 'receiver notices'
 $mine=@($notices.items|Where-Object referenceId -eq $cid)
 AssertCase ($mine.Count-ge2) 'incoming chat creates durable recipient-only history'
 $notice=$mine[0]
 AssertCase ((InvokeCase POST "/api/communication/notices/$($notice.id)/read" @{requestId=[guid]::NewGuid().ToString();read=$true} $a.token).Status-eq404) 'sender cannot mark receiver private notice read'
 $three=MessageCase $cid '[Kiểm thử] Tin thứ ba tới sau mốc hộp thư.' $a.token
 $null=NeedCase (InvokeCase POST '/api/communication/notices/read-all' @{requestId=[guid]::NewGuid().ToString();throughSequence=$notices.throughSequence} $b.token) 'read old notice snapshot'
 $new=NeedCase (InvokeCase GET '/api/communication/notices?state=unread' $null $b.token) 'unread notice after snapshot'
 AssertCase (@($new.items|Where-Object {$_.referenceId-eq$cid-and$_.sequence-gt$notices.throughSequence}).Count-ge1) 'read-all notices preserves notifications arriving after snapshot'
 $null=NeedCase (InvokeCase POST "/api/communication/notices/$($notice.id)/delete" @{requestId=[guid]::NewGuid().ToString()} $b.token) 'delete owned notice'
 $after=NeedCase (InvokeCase GET '/api/communication/notices' $null $b.token) 'notice history after deletion'
 AssertCase (@($after.items|Where-Object id -eq $notice.id).Count-eq0) 'deleted notice remains absent'

 $ticket=NeedCase (InvokeCase POST '/api/engagement/tickets' @{requestId=[guid]::NewGuid().ToString();subject='Kiểm thử thông báo hỗ trợ';message='Tôi cần kiểm tra việc lưu phản hồi hỗ trợ khi ứng dụng khách không mở.';referenceKind='none';referenceId=$null} $a.token) 'support fixture'
 $reply=NeedCase (InvokeCase POST "/api/engagement/tickets/$($ticket.id)/messages" @{requestId=[guid]::NewGuid().ToString();revision=$ticket.revision;message='Phản hồi kiểm thử được ghi trên máy chủ khi khách chưa mở hộp thư.'} $admin) 'admin support reply'
 $anotices=NeedCase (InvokeCase GET '/api/communication/notices' $null $a.token) 'support notice'
 AssertCase (@($anotices.items|Where-Object referenceId -eq $ticket.id).Count-ge1) 'support domain write creates a notice independent of chat screen'
 $null=NeedCase (InvokeCase POST "/api/engagement/tickets/$($ticket.id)/state" @{requestId=[guid]::NewGuid().ToString();revision=$reply.revision;closed=$true;note='Kết thúc yêu cầu hỗ trợ kiểm thử riêng'} $admin) 'close support fixture'
 DisableCase $b $admin
 AssertCase ((InvokeCase POST "/api/communication/conversations/$cid/messages" @{requestId=[guid]::NewGuid().ToString();text='Không gửi mới tới tài khoản đang bị khóa.';attachmentId=$null} $a.token).Status-in@(403,404,409)) 'blocked recipient cannot receive new chat'
 AssertCase ((InvokeCase GET "/api/communication/conversations/$cid/messages" $null $b.token).Status-eq401) 'blocked account token cannot read private history'
}finally{
 foreach($actor in $created){if(!$script:closed[$actor.id]){try{DisableCase $actor $admin}catch{Write-Output 'Isolation actor cleanup requires attention';throw}}}
 foreach($file in $files){if(Test-Path -LiteralPath $file){Remove-Item -LiteralPath $file}}
}
Write-Output "Completed $script:checks communication isolation checks. Created accounts are inactive; private evidence retained."
