$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$env:AWS_ACCESS_KEY_ID = 'test'
$env:AWS_SECRET_ACCESS_KEY = 'test'
$env:AWS_DEFAULT_REGION = 'us-east-1'
$env:AWS_PAGER = ''
$url = (Get-Content build\api-url.txt -Raw).Trim()

function Call($method, $target, $body) {
    $params = @{ Method = $method; Uri = $target; UseBasicParsing = $true }
    if ($body) { $params.Body = ($body | ConvertTo-Json -Compress); $params.ContentType = 'application/json' }
    try { $r = Invoke-WebRequest @params; $code = [int]$r.StatusCode; $content = $r.Content }
    catch { $code = [int]$_.Exception.Response.StatusCode; $content = $_.ErrorDetails.Message }
    Write-Host ("{0,-6} {1} -> {2}" -f $method, $target.Replace($url, '/items'), $code) -ForegroundColor Yellow
    if ($content) { Write-Host "       $content" }
    return $content
}

Write-Host "API: $url`n" -ForegroundColor Cyan
$a = Call POST $url @{ name = 'Laptop'; description = 'Lenovo, room 301' } | ConvertFrom-Json
$b = Call POST $url @{ name = 'Projector'; description = 'Epson' } | ConvertFrom-Json
Call POST $url @{ description = 'no name' } | Out-Null
Call GET $url | Out-Null
Call GET "$url/$($a.id)" | Out-Null
Call DELETE "$url/$($a.id)" | Out-Null
Call GET "$url/$($a.id)" | Out-Null
Call GET $url | Out-Null

Write-Host "`nDynamoDB scan (table Items):" -ForegroundColor Cyan
aws --endpoint-url http://localhost:4566 dynamodb scan --table-name Items --output table
