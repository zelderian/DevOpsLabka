$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot

$env:AWS_ACCESS_KEY_ID = 'test'
$env:AWS_SECRET_ACCESS_KEY = 'test'
$env:AWS_DEFAULT_REGION = 'us-east-1'
$env:AWS_PAGER = ''
$Endpoint = 'http://localhost:4566'
$Region = 'us-east-1'
$Table = 'Items'
$Function = 'devopslabka-items'
$ApiName = 'devopslabka-items-api'
$Stage = 'dev'

function Invoke-Aws {
    $out = & aws --endpoint-url $Endpoint --output json @args
    if ($LASTEXITCODE -ne 0) { throw "aws $($args -join ' ') failed" }
    if ($out) { return ($out -join "`n") | ConvertFrom-Json }
}

function Step($text) { Write-Host "`n== $text" -ForegroundColor Cyan }

Step 'LocalStack health'
for ($i = 0; $i -lt 30; $i++) {
    try { $health = Invoke-RestMethod "$Endpoint/_localstack/health"; break } catch { Start-Sleep 2 }
}
if (-not $health) { throw 'LocalStack is not running: docker compose up -d' }
$health.services | Select-Object dynamodb, lambda, apigateway | Format-List | Out-String | Write-Host

Step "DynamoDB table $Table"
$tables = (Invoke-Aws dynamodb list-tables).TableNames
if ($tables -notcontains $Table) {
    Invoke-Aws dynamodb create-table --table-name $Table `
        --attribute-definitions 'AttributeName=id,AttributeType=S' `
        --key-schema 'AttributeName=id,KeyType=HASH' `
        --billing-mode PAY_PER_REQUEST | Out-Null
    & aws --endpoint-url $Endpoint dynamodb wait table-exists --table-name $Table
}
(Invoke-Aws dynamodb describe-table --table-name $Table).Table | Select-Object TableName, TableStatus, @{n = 'BillingMode'; e = { $_.BillingModeSummary.BillingMode } } | Format-List | Out-String | Write-Host

Step 'IAM role for Lambda'
$roleName = 'devopslabka-lambda-role'
$trust = '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Service":"lambda.amazonaws.com"},"Action":"sts:AssumeRole"}]}'
$trustFile = Join-Path $env:TEMP 'devopslabka-trust.json'
Set-Content -Path $trustFile -Value $trust -Encoding ascii
$role = (Invoke-Aws iam list-roles).Roles | Where-Object RoleName -eq $roleName
if (-not $role) { $role = (Invoke-Aws iam create-role --role-name $roleName --assume-role-policy-document "file://$trustFile").Role }
$role.Arn

Step "Lambda $Function"
New-Item -ItemType Directory -Force build | Out-Null
Compress-Archive -Path lambda\handler.py -DestinationPath build\function.zip -Force
$existing = (Invoke-Aws lambda list-functions).Functions | Where-Object FunctionName -eq $Function
if ($existing) { Invoke-Aws lambda delete-function --function-name $Function | Out-Null }
$fn = Invoke-Aws lambda create-function --function-name $Function `
    --runtime python3.12 --handler handler.lambda_handler `
    --zip-file fileb://build/function.zip --role $role.Arn `
    --timeout 30 --environment "Variables={TABLE_NAME=$Table}"
& aws --endpoint-url $Endpoint lambda wait function-active-v2 --function-name $Function
$fn | Select-Object FunctionName, Runtime, Handler, FunctionArn | Format-List | Out-String | Write-Host

Step "API Gateway $ApiName"
(Invoke-Aws apigateway get-rest-apis).items | Where-Object name -eq $ApiName | ForEach-Object {
    Invoke-Aws apigateway delete-rest-api --rest-api-id $_.id | Out-Null
}
$api = Invoke-Aws apigateway create-rest-api --name $ApiName
$rootId = ((Invoke-Aws apigateway get-resources --rest-api-id $api.id).items | Where-Object path -eq '/').id
$items = Invoke-Aws apigateway create-resource --rest-api-id $api.id --parent-id $rootId --path-part items
$itemById = Invoke-Aws apigateway create-resource --rest-api-id $api.id --parent-id $items.id --path-part '{id}'
$uri = "arn:aws:apigateway:${Region}:lambda:path/2015-03-31/functions/$($fn.FunctionArn)/invocations"
$routes = @(
    @{ Resource = $items; Method = 'GET' },
    @{ Resource = $items; Method = 'POST' },
    @{ Resource = $itemById; Method = 'GET' },
    @{ Resource = $itemById; Method = 'DELETE' }
)
foreach ($r in $routes) {
    Invoke-Aws apigateway put-method --rest-api-id $api.id --resource-id $r.Resource.id `
        --http-method $r.Method --authorization-type NONE | Out-Null
    Invoke-Aws apigateway put-integration --rest-api-id $api.id --resource-id $r.Resource.id `
        --http-method $r.Method --type AWS_PROXY --integration-http-method POST --uri $uri | Out-Null
    Write-Host ("  {0,-6} {1}" -f $r.Method, $r.Resource.path)
}
Invoke-Aws lambda add-permission --function-name $Function --statement-id apigateway-invoke `
    --action lambda:InvokeFunction --principal apigateway.amazonaws.com `
    --source-arn "arn:aws:execute-api:${Region}:$($fn.FunctionArn.Split(':')[4]):$($api.id)/*/*/*" | Out-Null
Invoke-Aws apigateway create-deployment --rest-api-id $api.id --stage-name $Stage | Out-Null

$url = "$Endpoint/restapis/$($api.id)/$Stage/_user_request_/items"
Set-Content -Path build\api-url.txt -Value $url -Encoding ascii
Step 'Done'
Write-Host "API: $url" -ForegroundColor Green
