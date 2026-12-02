import json
import os
import uuid
from datetime import datetime, timezone

import boto3

TABLE = os.environ.get("TABLE_NAME", "Items")
table = boto3.resource("dynamodb").Table(TABLE)


def response(status, body=None):
    return {
        "statusCode": status,
        "headers": {"Content-Type": "application/json"},
        "body": "" if body is None else json.dumps(body, ensure_ascii=False),
    }


def create_item(event):
    try:
        data = json.loads(event.get("body") or "{}")
    except json.JSONDecodeError:
        return response(400, {"error": "body must be JSON"})
    name = str(data.get("name", "")).strip()
    if not name:
        return response(400, {"error": "field 'name' is required"})
    item = {
        "id": str(uuid.uuid4()),
        "name": name,
        "description": str(data.get("description", "")),
        "createdAt": datetime.now(timezone.utc).isoformat(),
    }
    table.put_item(Item=item)
    return response(201, item)


def get_item(item_id):
    item = table.get_item(Key={"id": item_id}).get("Item")
    if item is None:
        return response(404, {"error": "item not found"})
    return response(200, item)


def list_items():
    items = table.scan().get("Items", [])
    items.sort(key=lambda i: i.get("createdAt", ""))
    return response(200, items)


def delete_item(item_id):
    result = table.delete_item(Key={"id": item_id}, ReturnValues="ALL_OLD")
    if "Attributes" not in result:
        return response(404, {"error": "item not found"})
    return response(204)


def lambda_handler(event, context):
    method = event.get("httpMethod", "")
    parts = [p for p in (event.get("path") or "").split("/") if p]
    if not parts or parts[0] != "items" or len(parts) > 2:
        return response(404, {"error": "route not found"})
    item_id = parts[1] if len(parts) == 2 else None
    if item_id is None and method == "GET":
        return list_items()
    if item_id is None and method == "POST":
        return create_item(event)
    if item_id is not None and method == "GET":
        return get_item(item_id)
    if item_id is not None and method == "DELETE":
        return delete_item(item_id)
    return response(405, {"error": "method not allowed"})
