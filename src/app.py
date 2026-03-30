import boto3, os, json, uuid
from datetime import datetime

# Клієнти ініціалізуються один раз (фаза INIT) 
dynamodb = boto3.resource('dynamodb')
comprehend = boto3.client('comprehend', region_name='eu-central-1')
table = dynamodb.Table(os.environ['TABLE_NAME'])

def handler(event, context):
    # ЛОГУВАННЯ: Це допоможе нам побачити структуру запиту в CloudWatch 
    print(f"EVENT_RECEIVED: {json.dumps(event)}")
    
    try:
        # Визначаємо шлях та метод (API Gateway v2) 
        path = event.get('rawPath', event.get('path', ''))
        http_context = event.get('requestContext', {}).get('http', {})
        method = http_context.get('method', event.get('httpMethod', ''))

        # 1. НОВИЙ ЕНДПОІНТ: GET /archive/{id}/analysis 
        if "/analysis" in path and method == 'GET':
            # Отримуємо ID (очікуємо шлях /archive/ID/analysis)
            parts = [p for p in path.split('/') if p]
            if len(parts) < 2:
                return {"statusCode": 400, "body": json.dumps({"error": "ID missing"})}
            
            item_id = parts[1]
            record = table.get_item(Key={'id': item_id})
            
            if 'Item' not in record:
                return {"statusCode": 404, "body": json.dumps({"error": "Item not found"})}
            
            # Аналіз тексту через Amazon Comprehend [cite: 75, 182-185]
            text = record['Item'].get('content', '')
            res = comprehend.detect_sentiment(Text=text, LanguageCode='en')
            
            return {
                "statusCode": 200,
                "body": json.dumps({
                    "id": item_id,
                    "sentiment": res['Sentiment'],
                    "scores": res['SentimentScore']
                })
            }

        # 2. СТВОРЕННЯ ЗАПИСУ: POST /archive 
        if method == 'POST':
            body_str = event.get("body", "{}")
            # Якщо body прийшов як рядок, парсимо його
            body = json.loads(body_str) if isinstance(body_str, str) else body_str
            
            item = {
                "id": str(uuid.uuid4()),
                "content": body.get("content", "Default content"),
                "created_at": datetime.now().isoformat()
            }
            table.put_item(Item=item)
            return {"statusCode": 201, "body": json.dumps(item)}

        # 3. СТАТИСТИКА: GET /archive/stats
        if "/stats" in path:
            return {"statusCode": 200, "body": json.dumps({"archived": 12})}

        return {"statusCode": 404, "body": json.dumps({"error": "Not Found"})}

    except Exception as e:
        print(f"RUNTIME_ERROR: {str(e)}")
        return {"statusCode": 500, "body": json.dumps({"error": str(e)})}