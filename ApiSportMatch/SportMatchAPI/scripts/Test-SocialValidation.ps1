param([string]$BaseUrl='http://localhost:5006')
$ErrorActionPreference='Stop'
$login=Invoke-RestMethod -Uri "$BaseUrl/api/auth/login" -Method POST -ContentType 'application/json' -Body (@{identifier='owner@nvh.demo';password='Demo1234'}|ConvertTo-Json)
$headers=@{Authorization="Bearer $($login.accessToken)"}
$body=@{requestId=[guid]::NewGuid().ToString();venueId='cong-thuong-api';title='Kiểm thử validation ngày social';description='Dữ liệu chỉ để xác nhận ngày ngoài phạm vi bị chặn trước khi lưu.';minutes=90;capacity=12;price=89000;active=$true;courtIds=@(1)}
foreach($stamp in @('0001-01-01T00:00:00+00:00','9999-12-31T23:00:00+00:00')){
 $body.start=$stamp;$r=Invoke-WebRequest -Uri "$BaseUrl/api/social/events" -Method POST -Headers $headers -ContentType 'application/json' -Body ($body|ConvertTo-Json) -SkipHttpErrorCheck
 if([int]$r.StatusCode-ne400){throw "Expected 400 for out-of-range event year; got $($r.StatusCode)"};Write-Output 'PASS out-of-range social year returns 400 without overflow'
}
$body.start=[DateTimeOffset]::UtcNow.AddDays(2).ToString('o');$body.price=0
$r=Invoke-WebRequest -Uri "$BaseUrl/api/social/events" -Method POST -Headers $headers -ContentType 'application/json' -Body ($body|ConvertTo-Json) -SkipHttpErrorCheck
if([int]$r.StatusCode-ne400){throw 'Zero price must fail validation'}
Write-Output 'PASS zero ticket price rejected'
Write-Output 'Completed 3 social boundary validation checks; no event created.'
