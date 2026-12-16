param([string]$BaseUrl = 'http://localhost:5006')
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Net.Http
$base = $BaseUrl.TrimEnd('/')
function Login([string]$id) {
    $body = @{ identifier = $id; password = 'Demo1234' } | ConvertTo-Json
    return (Invoke-RestMethod -Uri "$base/api/auth/login" -Method Post -ContentType 'application/json; charset=utf-8' -Body $body).accessToken
}
function Assert([bool]$condition, [string]$message) {
    if (-not $condition) { throw $message }
    Write-Output "PASS: $message"
}
$client = [System.Net.Http.HttpClient]::new()
try {
    $customerA = Login 'demo@nvh.vn'
    $customerB = Login 'minhphat@nvh.demo'
    $owner = Login 'owner@nvh.demo'
    $otherOwner = Login 'other-owner@nvh.demo'
    $date = [DateTimeOffset]::UtcNow.ToOffset([TimeSpan]::FromHours(7)).Date.AddDays(29).ToString('yyyy-MM-dd')
    $availability = Invoke-RestMethod "$base/api/venues/cong-thuong-api/availability?date=$date"
    $court = $null; $slot = $null
    foreach ($c in $availability.courts) {
        $free = @($c.slots | Where-Object { $_.available })
        if ($free.Count -gt 0) { $court = $c; $slot = $free[0]; break }
    }
    if ($null -eq $slot) { throw 'No available smoke-test slot in 29 days.' }
    $a = @{ requestId = [guid]::NewGuid().ToString(); courtId = $court.id; date = $date; startHour = $slot.hour; hours = 1; contactName = 'API smoke test'; contactPhone = '0901234567'; expectedHourlyPrice = $court.pricePerHour }
    $b = $a.Clone(); $b.requestId = [guid]::NewGuid().ToString()
    function Request([string]$method, [string]$path, [string]$token, $data = $null) {
        $request = [System.Net.Http.HttpRequestMessage]::new([System.Net.Http.HttpMethod]::new($method), "$base$path")
        if ($token) { $request.Headers.Authorization = [System.Net.Http.Headers.AuthenticationHeaderValue]::new('Bearer', $token) }
        if ($null -ne $data) {
            $request.Content = [System.Net.Http.StringContent]::new(($data | ConvertTo-Json -Depth 8), [Text.Encoding]::UTF8, 'application/json')
        }
        return $request
    }
    $requests = @((Request 'POST' '/api/bookings' $customerA $a), (Request 'POST' '/api/bookings' $customerB $b))
    $tasks = @($client.SendAsync($requests[0]), $client.SendAsync($requests[1]))
    $responses = @($tasks[0].GetAwaiter().GetResult(), $tasks[1].GetAwaiter().GetResult())
    $codes = @($responses | ForEach-Object { [int]$_.StatusCode })
    Assert (($codes | Where-Object { $_ -eq 201 }).Count -eq 1 -and ($codes | Where-Object { $_ -eq 409 }).Count -eq 1) 'Two concurrent customers: one created, one conflict'
    $winner = if ($codes[0] -eq 201) { 0 } else { 1 }
    $token = if ($winner -eq 0) { $customerA } else { $customerB }
    $loserToken = if ($winner -eq 0) { $customerB } else { $customerA }
    $input = if ($winner -eq 0) { $a } else { $b }
    $booking = $responses[$winner].Content.ReadAsStringAsync().GetAwaiter().GetResult() | ConvertFrom-Json
    $replay = $client.SendAsync((Request 'POST' '/api/bookings' $token $input)).GetAwaiter().GetResult()
    Assert ([int]$replay.StatusCode -eq 200) 'Repeated RequestId returns the existing booking'
    $path = "/api/bookings/$($booking.id)"
    $wrong = $client.SendAsync((Request 'GET' $path $loserToken)).GetAwaiter().GetResult()
    Assert ([int]$wrong.StatusCode -eq 404) 'Another customer cannot read the booking'
    $receipt = @{ revision = $booking.revision }
    $wrong = $client.SendAsync((Request 'POST' "$path/onsite-payment" $token $receipt)).GetAwaiter().GetResult()
    Assert ([int]$wrong.StatusCode -eq 403) 'Customer cannot confirm payment'
    $wrong = $client.SendAsync((Request 'POST' "$path/onsite-payment" $otherOwner $receipt)).GetAwaiter().GetResult()
    Assert ([int]$wrong.StatusCode -eq 404) 'An unrelated owner cannot confirm payment'
    $paid = $client.SendAsync((Request 'POST' "$path/onsite-payment" $owner $receipt)).GetAwaiter().GetResult()
    Assert ([int]$paid.StatusCode -eq 200) 'Assigned owner records payment'
    $again = $client.SendAsync((Request 'POST' "$path/onsite-payment" $owner $receipt)).GetAwaiter().GetResult()
    Assert ([int]$again.StatusCode -eq 409) 'A repeated receipt is rejected'
    $read = $client.SendAsync((Request 'GET' $path $token)).GetAwaiter().GetResult()
    $updated = $read.Content.ReadAsStringAsync().GetAwaiter().GetResult() | ConvertFrom-Json
    Assert ($updated.status -eq 'paid_at_venue') 'Customer reads updated shared status'
    Write-Output 'One labeled smoke-test booking remains in the database; no real payment was performed.'
} finally { $client.Dispose() }
