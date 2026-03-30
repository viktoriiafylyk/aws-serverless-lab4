# modules/lambda/main.tf

variable "function_name" { type = string }
variable "source_file" { type = string }
variable "dynamodb_table_arn" { type = string }
variable "dynamodb_table_name" { type = string }

# ДОДАНО ДЛЯ ВАРІАНТУ 21: Змінні для S3 архіву
variable "archive_bucket_arn" { type = string }
variable "archive_bucket_name" { type = string }

# Автоматична генерація ZIP-архіву
data "archive_file" "lambda_zip" {
  type        = "zip"
  source_file = var.source_file
  output_path = "${path.module}/app.zip"
}

# Створення IAM-ролі виконання 
resource "aws_iam_role" "lambda_exec" {
  name = "${var.function_name}_role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      # Для Lambda використовується сервіс lambda, а не ec2
      Principal = { Service = "lambda.amazonaws.com" }
    }]
  })
}

# Базова політика для логів CloudWatch
resource "aws_iam_role_policy_attachment" "lambda_logs" {
  role       = aws_iam_role.lambda_exec.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

# МОДИФІКОВАНО: Кастомна політика доступу до DynamoDB та S3
resource "aws_iam_role_policy" "lambda_permissions" {
  name = "lambda_permissions_policy"
  role = aws_iam_role.lambda_exec.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        # ДОДАНО: Права на Scan та Delete для архівації
        Action   = [
          "dynamodb:GetItem",
          "dynamodb:PutItem",
          "dynamodb:UpdateItem",
          "dynamodb:DeleteItem",
          "dynamodb:Scan",
          "dynamodb:Query"
        ]
        Resource = var.dynamodb_table_arn
      },
      {
        Effect   = "Allow"
        # ДОДАНО: Дозвіл на запис архівних файлів у S3
        Action   = ["s3:PutObject"]
        Resource = "${var.archive_bucket_arn}/*"
      }, 
      {
        Effect   = "Allow"
        Action   = ["comprehend:DetectSentiment"]
        Resource = "*" # Comprehend зазвичай не потребує специфічного ARN для цього методу
      }
    ]
  })
}

# Конфігурація середовища виконання AWS Lambda
resource "aws_lambda_function" "api_handler" {
  filename         = data.archive_file.lambda_zip.output_path
  function_name    = var.function_name
  role             = aws_iam_role.lambda_exec.arn
  handler          = "app.handler"
  runtime          = "python3.12"
  source_code_hash = data.archive_file.lambda_zip.output_base64sha256

  environment {
    variables = {
      TABLE_NAME     = var.dynamodb_table_name
      # ДОДАНО ДЛЯ ВАРІАНТУ 21: Назва бакету для коду Python
      ARCHIVE_BUCKET = var.archive_bucket_name
    }
  }
}

output "invoke_arn" { value = aws_lambda_function.api_handler.invoke_arn }
output "function_name" { value = aws_lambda_function.api_handler.function_name }
output "function_arn" { value = aws_lambda_function.api_handler.arn }