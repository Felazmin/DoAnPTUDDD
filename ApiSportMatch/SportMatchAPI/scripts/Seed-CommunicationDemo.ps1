param([string]$BaseUrl='http://localhost:5007')
$ErrorActionPreference='Stop'
function Id($key){$hash=[Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes("SportMatch:communication-demo:$key"));([guid]::new([byte[]]$hash[0..15])).ToString()}
function Call($method,$path,$token,$body=$null){$p=@{Method=$method;Uri="$BaseUrl$path";Headers=@{};TimeoutSec=40};if($token){$p.Headers.Authorization="Bearer $token"};if($null-ne$body){$p.ContentType='application/json; charset=utf-8';$p.Body=$body|ConvertTo-Json -Compress -Depth 10};Invoke-RestMethod @p}
function Login($identifier){(Call POST '/api/auth/login' '' @{identifier=$identifier;password='Demo1234'}).accessToken}
$hung=Login 'demo@nvh.vn';$phat=Login 'minhphat@nvh.demo';$owner=Login 'owner@nvh.demo'
$hungId=(Call GET '/api/auth/me' $hung).id;$phatId=(Call GET '/api/auth/me' $phat).id;$ownerId=(Call GET '/api/auth/me' $owner).id
$c=Call POST '/api/communication/conversations' $hung @{requestId=(Id 'pair:hung-phat');peerId=$phatId}
$null=Call POST "/api/communication/conversations/$($c.id)/messages" $hung @{requestId=(Id 'message:hung-phat:1');text='Phát ơi, cuối tuần mình cùng chơi cầu lông nhé? Bạn rảnh sáng hay chiều?';attachmentId=$null}
$m=Call POST "/api/communication/conversations/$($c.id)/messages" $phat @{requestId=(Id 'message:hung-phat:2');text='Mình rảnh sáng Chủ nhật. Mình cùng tìm sân và đặt lịch trên SportMatch nha!';attachmentId=$null}
$v=Call POST '/api/communication/conversations' $hung @{requestId=(Id 'pair:hung-owner');peerId=$ownerId}
$null=Call POST "/api/communication/conversations/$($v.id)/messages" $hung @{requestId=(Id 'message:hung-owner:1');text='Chào anh, nhóm em muốn hỏi sân còn khung giờ buổi sáng cuối tuần không ạ?';attachmentId=$null}
$null=Call POST "/api/communication/conversations/$($v.id)/messages" $owner @{requestId=(Id 'message:hung-owner:2');text='Chào em, em xem lịch trống trên trang sân nhé. Nếu cần hỗ trợ chọn sân, em nhắn anh giờ dự kiến của nhóm nha.';attachmentId=$null}
Write-Host 'Seeded natural conversations for existing demo actors; no accounts or passwords changed. UUID retries are safe.'

