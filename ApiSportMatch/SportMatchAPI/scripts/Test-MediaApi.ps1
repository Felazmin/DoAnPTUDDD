param([string]$BaseUrl='http://localhost:5006')
. (Join-Path $PSScriptRoot 'Approve-TestVenue.ps1')
$ErrorActionPreference='Stop';$script:checks=0;$script:media=@();$vid=$null;$customerId=$null
function Check($Ok,[string]$Label){if(!$Ok){throw "FAIL $Label"};$script:checks++;Write-Output "PASS $Label"}
function Call($Method,$Path,$Body=$null,$Token=''){$p=@{Method=$Method;Uri="$BaseUrl$Path";SkipHttpErrorCheck=$true;TimeoutSec=30};if($Token){$p.Headers=@{Authorization="Bearer $Token"}};if($null-ne$Body){$p.Body=$Body|ConvertTo-Json -Depth 10 -Compress;$p.ContentType='application/json; charset=utf-8'};for($attempt=0;$attempt-lt4;$attempt++){$r=Invoke-WebRequest @p;if([int]$r.StatusCode-ne429){break};Write-Output 'Waiting for fixture rate window...'|Out-Host;Start-Sleep -Seconds 22};$d=$null;if($r.Content){try{$d=$r.Content|ConvertFrom-Json}catch{}};@{Status=[int]$r.StatusCode;Data=$d;Response=$r}}
function Login($Id){$r=Call POST '/api/auth/login' @{identifier=$Id;password='Demo1234'};if($r.Status-ne200){throw 'Login failed'};$r.Data.accessToken}
function Upload($Path,$File,$Revision,$Token,$Id=([guid]::NewGuid().ToString())){
  $p=@{Method='POST';Uri="$BaseUrl$Path";Form=@{requestId=$Id;revision=$Revision;file=(Get-Item -LiteralPath $File)};SkipHttpErrorCheck=$true;TimeoutSec=60};if($Token){$p.Headers=@{Authorization="Bearer $Token"}}
  for($i=0;$i-lt4;$i++){$r=Invoke-WebRequest @p;if([int]$r.StatusCode-ne429){break};Write-Output 'Waiting for upload rate window...'|Out-Host;Start-Sleep -Seconds 22}
  $d=$null;if($r.Content){try{$d=$r.Content|ConvertFrom-Json}catch{}};if([int]$r.StatusCode-eq200){$script:media+=$Id};@{Status=[int]$r.StatusCode;Data=$d;Id=$Id}
}
function Gallery{(Call GET "/api/owner/venues/$vid/media" $null $owner).Data}
function Avatar{(Call GET '/api/media/avatar' $null $customer).Data}
$temp=Join-Path $PSScriptRoot '../.tmp/media-tests';New-Item -ItemType Directory -Path $temp -Force|Out-Null
$png=Join-Path $temp 'san-thu-nghiem.png';Copy-Item -LiteralPath 'D:\PTUDDD\test_do_an\assets\figma\ae34c.png' -Destination $png -Force
$fake=Join-Path $temp 'gia-mao.png';[IO.File]::WriteAllText($fake,'<script>invalid image</script>')
$badExt=Join-Path $temp 'khong-hop-le.exe';Copy-Item -LiteralPath $png -Destination $badExt -Force
$oversize=Join-Path $temp 'qua-lon.png';[IO.File]::WriteAllBytes($oversize,[byte[]]::new(5*1024*1024+1))
$pdf=Join-Path $temp 'giay-to.pdf';$objects=@('<< /Type /Catalog /Pages 2 0 R >>','<< /Type /Pages /Kids [3 0 R] /Count 1 >>','<< /Type /Page /Parent 2 0 R /MediaBox [0 0 200 200] /Contents 4 0 R >>',"<< /Length 0 >>`nstream`n`nendstream");$text="%PDF-1.4`n";$offsets=@(0);for($i=0;$i-lt$objects.Count;$i++){$offsets+=([Text.Encoding]::ASCII.GetByteCount($text));$text+="$($i+1) 0 obj`n$($objects[$i])`nendobj`n"};$xref=[Text.Encoding]::ASCII.GetByteCount($text);$text+="xref`n0 5`n0000000000 65535 f `n";foreach($offset in $offsets|Select-Object -Skip 1){$text+=$offset.ToString('0000000000')+" 00000 n `n"};$text+="trailer`n<< /Size 5 /Root 1 0 R >>`nstartxref`n$xref`n%%EOF`n";[IO.File]::WriteAllText($pdf,$text,[Text.Encoding]::ASCII)
$jpg=Join-Path $temp 'anh-jpeg.jpg';Add-Type -AssemblyName System.Drawing;$bitmap=[Drawing.Bitmap]::new(8,8);try{$bitmap.SetPixel(0,0,[Drawing.Color]::Green);$bitmap.Save($jpg,[Drawing.Imaging.ImageFormat]::Jpeg)}finally{$bitmap.Dispose()}
$unicode=Join-Path $temp 'Ảnh sân kiểm thử.jpg';Copy-Item -LiteralPath 'D:\PTUDDD\test_do_an\assets\figma\c0697.png' -Destination $unicode -Force
$owner=Login 'owner@nvh.demo';$other=Login 'other-owner@nvh.demo';$staff=Login '0909000001'
$customerId=[guid]::NewGuid().ToString();$email="media.$([guid]::NewGuid().ToString('N'))@example.demo";$reg=Call POST '/api/auth/register' @{requestId=$customerId;name='Kiểm thử tài khoản API media';identifier=$email;password='Demo1234';consent=$true;recoveryCode=[Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(20))};if($reg.Status-ne201){throw 'Customer fixture failed'};$customer=Login $email
$venueInput=@{requestId=[guid]::NewGuid().ToString();name='Kiểm thử ảnh API '+[guid]::NewGuid().ToString('N').Substring(0,8);address='73/1 Nguyễn Đỗ Cung, Tây Thạnh, TP.HCM';sport='Cầu lông';phone='0901234567';openHour=6;closeHour=22;active=$true};$v=(Call POST '/api/owner/venues' $venueInput $owner).Data;$vid=$v.id
try{
  Check ((Upload '/api/media/avatar' $png (Avatar).targetRevision '').Status-eq401) 'anonymous cannot upload avatar'
  Check ((Upload '/api/media/avatar' $fake (Avatar).targetRevision $customer).Status-eq400) 'fake PNG content rejected'
  Check ((Upload '/api/media/avatar' $badExt (Avatar).targetRevision $customer).Status-eq400) 'executable extension rejected even with PNG bytes'
  Check ((Upload '/api/media/avatar' $oversize (Avatar).targetRevision $customer).Status-eq400) 'oversize image rejected'
  Check ((Upload '/api/media/avatar' $pdf (Avatar).targetRevision $customer).Status-eq400) 'PDF cannot become public avatar'
  $a=Avatar;$avatar1=Upload '/api/media/avatar' $png $a.targetRevision $customer
  Check ($avatar1.Status-eq200) 'customer uploads avatar'
  Check ((Upload '/api/media/avatar' $png $a.targetRevision $customer $avatar1.Id).Status-eq200) 'same avatar request safely replays'
  Check ((Call GET '/api/auth/me' $null $customer).Data.avatarFileId-eq$avatar1.Id) 'profile references server avatar'
  $read=Call GET "/api/media/$($avatar1.Id)";Check ($read.Status-eq200-and$read.Response.Headers.'Content-Type'-contains'image/png') 'active avatar available on another device without server path'
  Check ((Upload '/api/media/avatar' $png $a.targetRevision $customer).Status-eq409) 'stale profile revision cannot replace avatar'
  $avatar2=Upload '/api/media/avatar' $png (Avatar).targetRevision $customer
  Check ($avatar2.Status-eq200-and(Call GET "/api/media/$($avatar1.Id)").Status-eq404) 'avatar replacement removes old public file'
  Check ((Call DELETE "/api/media/$($avatar2.Id)?revision=x&targetRevision=x" $null $other).Status-eq404) 'other user cannot delete avatar'
  $g=Gallery;$photo1=Upload "/api/owner/venues/$vid/media/photo" $png $g.targetRevision $owner
  Check ($photo1.Status-eq200-and(Gallery).coverId-eq$photo1.Id) 'first venue photo becomes cover'
  Check ((Upload "/api/owner/venues/$vid/media/photo" $png (Gallery).targetRevision $customer).Status-eq403) 'customer cannot upload venue photos'
  Check ((Upload "/api/owner/venues/$vid/media/photo" $png (Gallery).targetRevision $staff).Status-eq403) 'employee cannot upload owner photos'
  Check ((Upload "/api/owner/venues/$vid/media/photo" $png (Gallery).targetRevision $other).Status-eq404) 'other owner cannot write venue media'
  $photo2=Upload "/api/owner/venues/$vid/media/photo" $png (Gallery).targetRevision $owner
  $g=Gallery;Check ((Call POST "/api/owner/venues/$vid/media/$($photo2.Id)/cover" @{revision=$g.targetRevision} $owner).Status-eq200) 'owner selects cover'
  $doc=Upload "/api/owner/venues/$vid/media/document" $pdf (Gallery).targetRevision $owner
  Check ($doc.Status-eq200) 'owner uploads private PDF'
  Approve-TestVenue $BaseUrl $owner $vid
  $public=((Call GET '/api/venues').Data|Where-Object id -eq $vid);Check ($public.coverFileId-eq$photo2.Id-and$public.photoIds.Count-eq2) 'customer catalog exposes only public photos and correct cover'
  Check ((Call GET "/api/media/$($doc.Id)").Status-eq404) 'anonymous cannot read legal document'
  Check ((Call GET "/api/media/$($doc.Id)" $null $customer).Status-eq404) 'customer cannot read legal document'
  Check ((Call GET "/api/media/$($doc.Id)" $null $staff).Status-eq404) 'assigned employee cannot read legal document'
  Check ((Call GET "/api/media/$($doc.Id)" $null $other).Status-eq404) 'other owner cannot read legal document'
  $private=Call GET "/api/media/$($doc.Id)" $null $owner;Check ($private.Status-eq200-and$private.Response.Headers.'Cache-Control'-contains'no-store'-and$private.Response.Headers.'Content-Disposition') 'owner reads private document with noncacheable attachment headers'
  Check ((Call GET "/api/owner/venues/$vid/media" $null $customer).Status-eq403) 'customer cannot list private metadata'
  Check ((Call GET '/api/venues').Response.Content-notmatch'giay-to.pdf') 'public catalog does not expose legal filenames'
  Check ((Call GET "/App_Data/uploads/$($doc.Id.Replace('-','')).bin").Status-eq404) 'storage directory is not exposed as static files'
  $g=Gallery;Check ((Call DELETE "/api/media/$($photo2.Id)?revision=wrong&targetRevision=$([uri]::EscapeDataString($g.targetRevision))" $null $owner).Status-eq409) 'stale file deletion rejected'
  $f=$g.photos|Where-Object id -eq $photo2.Id;Check ((Call DELETE "/api/media/$($f.id)?revision=$([uri]::EscapeDataString($f.revision))&targetRevision=$([uri]::EscapeDataString($g.targetRevision))" $null $owner).Status-eq200) 'owner deletes selected cover'
  Check ((Gallery).coverId-eq$photo1.Id-and(Call GET "/api/media/$($photo2.Id)").Status-eq404) 'deleting cover selects remaining photo and revokes old URL'
  for($i=0;$i-lt9;$i++){if((Upload "/api/owner/venues/$vid/media/photo" $png (Gallery).targetRevision $owner).Status-ne200){throw 'Photo limit fixture failed'}}
  Check ((Upload "/api/owner/venues/$vid/media/photo" $png (Gallery).targetRevision $owner).Status-eq400) 'venue photo count bounded at ten'
  for($i=0;$i-lt4;$i++){if((Upload "/api/owner/venues/$vid/media/document" $pdf (Gallery).targetRevision $owner).Status-ne200){throw 'Document limit fixture failed'}}
  Check ((Upload "/api/owner/venues/$vid/media/document" $pdf (Gallery).targetRevision $owner).Status-eq400) 'private documents bounded at five'
  $jpeg=Upload '/api/media/avatar' $jpg (Avatar).targetRevision $customer
  Check ($jpeg.Status-eq200-and$jpeg.Data.file.contentType-eq'image/jpeg') 'JPEG photo accepted using actual file signature'
  $utf=Upload '/api/media/avatar' $unicode (Avatar).targetRevision $customer
  Check ($utf.Status-eq200-and$utf.Data.file.fileName-eq'Ảnh sân kiểm thử.jpg') 'real venue photo and Vietnamese filename preserved'
}finally{
  if($vid){$g=Gallery;foreach($f in @($g.photos)+@($g.documents)){$g=Gallery;$null=Call DELETE "/api/media/$($f.id)?revision=$([uri]::EscapeDataString($f.revision))&targetRevision=$([uri]::EscapeDataString($g.targetRevision))" $null $owner};$current=((Call GET '/api/owner/venues' $null $owner).Data|Where-Object id -eq $vid);$close=@{}+$venueInput;$close.active=$false;$close.revision=$current.revision;$null=Call PUT "/api/owner/venues/$vid" $close $owner}
  if($customer){$a=Avatar;if($a.avatar){$null=Call DELETE "/api/media/$($a.avatar.id)?revision=$([uri]::EscapeDataString($a.avatar.revision))&targetRevision=$([uri]::EscapeDataString($a.targetRevision))" $null $customer}}
  if($customerId){$safe=[guid]$customerId;$null=sqlcmd -S DESKTOP-APOS0VF -E -C -d SportMatchDb -Q "SET NOCOUNT ON; UPDATE Users SET Active=0,SecurityVersion=SecurityVersion+1 WHERE Id='$safe' AND DisplayName LIKE N'Kiểm thử tài khoản API%';" -b}
}
Write-Output "Completed $script:checks media SQL/API checks; gallery files removed; submitted evidence retained; fixture accounts/venue inactive."
