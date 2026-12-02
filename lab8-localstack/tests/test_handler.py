import importlib
import json
import os
import sys

import boto3
import pytest
from moto import mock_aws

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "lambda"))


@pytest.fixture
def handler(monkeypatch):
    monkeypatch.setenv("AWS_DEFAULT_REGION", "us-east-1")
    monkeypatch.setenv("AWS_ACCESS_KEY_ID", "test")
    monkeypatch.setenv("AWS_SECRET_ACCESS_KEY", "test")
    monkeypatch.setenv("TABLE_NAME", "Items")
    with mock_aws():
        boto3.client("dynamodb").create_table(
            TableName="Items",
            KeySchema=[{"AttributeName": "id", "KeyType": "HASH"}],
            AttributeDefinitions=[{"AttributeName": "id", "AttributeType": "S"}],
            BillingMode="PAY_PER_REQUEST",
        )
        import handler as module
        yield importlib.reload(module)


def call(h, method, path, body=None):
    event = {"httpMethod": method, "path": path, "body": json.dumps(body) if body else None}
    return h.lambda_handler(event, None)


def test_crud(handler):
    created = call(handler, "POST", "/items", {"name": "laptop", "description": "lab8"})
    assert created["statusCode"] == 201
    item = json.loads(created["body"])
    assert call(handler, "GET", f"/items/{item['id']}")["statusCode"] == 200
    assert len(json.loads(call(handler, "GET", "/items")["body"])) == 1
    assert call(handler, "DELETE", f"/items/{item['id']}")["statusCode"] == 204
    assert call(handler, "GET", f"/items/{item['id']}")["statusCode"] == 404


def test_validation(handler):
    assert call(handler, "POST", "/items", {"description": "no name"})["statusCode"] == 400
    assert call(handler, "PUT", "/items")["statusCode"] == 405
    assert call(handler, "GET", "/unknown")["statusCode"] == 404
    assert call(handler, "DELETE", "/items/missing")["statusCode"] == 404
