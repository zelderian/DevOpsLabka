# Лабораторна №8 — serverless у LocalStack (Lambda + API Gateway + DynamoDB)

HTTP API для обліку обладнання: створення, перегляд і видалення записів.

```mermaid
flowchart LR
    C[HTTP-клієнт<br/>test.ps1 / curl] -->|REST| G[API Gateway<br/>devopslabka-items-api, stage dev]
    G -->|AWS_PROXY| L[Lambda devopslabka-items<br/>python3.12, handler.lambda_handler]
    L -->|boto3| D[(DynamoDB<br/>таблиця Items, ключ id)]
    subgraph LocalStack :4566
      G
      L
      D
    end
```

| Метод | Шлях | Дія | Відповідь |
|---|---|---|---|
| POST | `/items` | створити запис `{name, description}` | 201 / 400 |
| GET | `/items` | список записів | 200 |
| GET | `/items/{id}` | один запис | 200 / 404 |
| DELETE | `/items/{id}` | видалити запис | 204 / 404 |

```
docker-compose.yml   LocalStack (lambda, apigateway, dynamodb, iam), доступ до Docker для запуску Lambda
lambda/handler.py    код Lambda: маршрутизація за httpMethod/path, робота з DynamoDB через boto3
deploy.ps1           розгортання через AWS CLI: таблиця → IAM-роль → Lambda → API Gateway → deployment
test.ps1             перевірка API HTTP-клієнтом і вміст таблиці
tests/               юніт-тести handler з moto (запускаються в CI)
```

## Встановлення

- Docker Desktop;
- AWS CLI v2: `winget install Amazon.AWSCLI` (перевірка `aws --version`);
- LocalStack запускається з образу `localstack/localstack:4.12` — останні версії без auth token.
  Для новіших образів задайте `LOCALSTACK_IMAGE` і `LOCALSTACK_AUTH_TOKEN` (безкоштовний Hobby-акаунт).

Ключі AWS не потрібні: скрипти задають `AWS_ACCESS_KEY_ID=test`, регіон `us-east-1`, endpoint `http://localhost:4566`.

## Послідовність розгортання

```powershell
cd lab8-localstack
docker compose up -d                 # LocalStack на localhost:4566
.\deploy.ps1                         # створює ресурси, друкує URL API
.\test.ps1                           # POST, GET, DELETE, 400/404 і scan таблиці
```

`deploy.ps1` ідемпотентний: повторний запуск перестворює Lambda й API з актуальним кодом, таблиця з даними лишається.

1. **DynamoDB**: `create-table Items` (ключ `id`, PAY_PER_REQUEST).
2. **IAM**: роль `devopslabka-lambda-role` з trust policy для `lambda.amazonaws.com`.
3. **Lambda**: zip з `handler.py` → `create-function` (python3.12, змінна `TABLE_NAME=Items`).
4. **API Gateway**: REST API, ресурси `/items` і `/items/{id}`, методи з інтеграцією `AWS_PROXY` на Lambda,
   `add-permission` для `apigateway.amazonaws.com`, `create-deployment` у stage `dev`.
5. URL: `http://localhost:4566/restapis/<api-id>/dev/_user_request_/items` (зберігається в `build/api-url.txt`).

Ручна перевірка:

```powershell
$url = Get-Content build\api-url.txt
Invoke-RestMethod $url -Method Post -ContentType application/json -Body '{"name":"Laptop"}'
Invoke-RestMethod $url
aws --endpoint-url http://localhost:4566 dynamodb scan --table-name Items
aws --endpoint-url http://localhost:4566 logs tail /aws/lambda/devopslabka-items
```

Зупинка: `docker compose down` (стан LocalStack не зберігається).
