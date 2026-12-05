# Sends read-only test traffic to BrewFlow so monitoring has data to show.
param(
    [string]$BaseUrl = "http://localhost:3000",
    [int]$Rounds = 30
)

$results = @{}

function Send-TestRequest($name, $path, $extra = @()) {
    $code = curl.exe -s -o NUL --max-time 15 -w "%{http_code}" @extra "$BaseUrl$path"
    $results["$name -> $code"]++
}

$first = curl.exe -s -o NUL --max-time 15 -w "%{http_code}" "$BaseUrl/api/products"
if ($first -ne "200") {
    Write-Host "The API is not ready at $BaseUrl (got $first)."
    exit 1
}

foreach ($i in 1..$Rounds) {
    Write-Host "Round $i of $Rounds"
    Send-TestRequest "menu" "/api/products"
    Send-TestRequest "one product" "/api/products/$(($i % 5) + 1)"
    Send-TestRequest "missing product" "/api/products/999999"
    Send-TestRequest "orders without login" "/api/orders"
    Send-TestRequest "users without login" "/api/users"

    if ($i % 3 -eq 0) {
        Send-TestRequest "wrong password" "/api/auth/me" @("-u", "demo-user:wrong-password")
    }

    # Every 10th round: 6 requests at the same time
    if ($i % 10 -eq 0) {
        $burst = @("-s", "-Z", "--max-time", "15", "-w", "%{http_code}\n")
        foreach ($j in 1..6) { $burst += @("-o", "NUL", "$BaseUrl/api/products") }
        foreach ($code in (curl.exe @burst)) { $results["burst -> $code"]++ }
    }

    Start-Sleep -Seconds 1
}

$results.GetEnumerator() | Sort-Object Name | Format-Table Name, Value -AutoSize
