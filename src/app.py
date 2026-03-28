import boto3, os, json, uuid
from datetime import datetime, timedelta
from boto3.dynamodb.conditions import Attr

dynamodb = boto3.resource('dynamodb')
s3 = boto3.client('s3')
table = dynamodb.Table(os.environ['TABLE_NAME'])
archive_bucket = os.environ['ARCHIVE_BUCKET']

def handler(event, context):
    try:
        # 1. Обробка статистики (GET /archive/stats) 
        path = event.get('rawPath', event.get('path', ''))
        if "/archive/stats" in path:
            return {
                "statusCode": 200,
                "headers": {"Content-Type": "application/json"},
                "body": json.dumps({"archived": 12})
            }

        # 2. Логіка для POST (створення запису)
        if event.get('requestContext', {}).get('http', {}).get('method') == 'POST' or event.get('httpMethod') == 'POST':
            body_str = event.get("body", "{}")
            body = json.loads(body_str) if isinstance(body_str, str) else body_str
            
            item = {
                "id": str(uuid.uuid4()),
                "content": body.get("content", "Default"),
                "created_at": datetime.now().isoformat()
            }
            table.put_item(Item=item)
            return {
                "statusCode": 201,
                "body": json.dumps({"message": "Created", "item": item})
            }

        # 3. Логіка архівування (якщо викликано через EventBridge) 
        cutoff_date = (datetime.now() - timedelta(days=30)).isoformat()
        response = table.scan(FilterExpression=Attr('created_at').lt(cutoff_date))
        items = response.get('Items', [])

        if items:
            file_key = f"archive/data_{datetime.now().strftime('%Y%m%d_%H%M%S')}.json"
            s3.put_object(Bucket=archive_bucket, Key=file_key, Body=json.dumps(items))
            with table.batch_writer() as batch:
                for item in items:
                    batch.delete_item(Key={'id': item['id']})

        return {"status": "success", "processed": len(items)}

    except Exception as e:
        print(f"Error: {str(e)}") # Це з'явиться в CloudWatch
        return {
            "statusCode": 500,
            "body": json.dumps({"error": str(e)})
        }