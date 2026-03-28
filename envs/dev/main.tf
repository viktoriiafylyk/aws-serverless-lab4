
provider "aws" {
  region = "eu-central-1"
}

locals {
  prefix = "fylyk-viktoriia-21"
}

# 1. Виклик модуля бази даних (DynamoDB)
module "database" {
  source     = "../../modules/dynamodb"
  table_name = "${local.prefix}-table"
}

# 2. НОВИЙ МОДУЛЬ: Бакет для зберігання архівів (S3)
module "archive_s3" {
  source      = "../../modules/s3"
  bucket_name = "${local.prefix}-archive-storage"
}

# 3. Виклик модуля Лямбди (Backend)
module "backend" {
  source              = "../../modules/lambda"
  function_name       = "${local.prefix}-api-handler"
  source_file         = "${path.root}/../../src/app.py"
  dynamodb_table_arn  = module.database.table_arn
  dynamodb_table_name = module.database.table_name

  # ПЕРЕДАЧА ДАНИХ S3 ДЛЯ ВАРІАНТУ 21:
  archive_bucket_arn  = module.archive_s3.bucket_arn
  archive_bucket_name = module.archive_s3.bucket_name
}

# 4. НОВИЙ МОДУЛЬ: Планувальник EventBridge (щодня о 02:00)
module "scheduler" {
  source        = "../../modules/eventbridge"
  lambda_arn    = module.backend.function_arn
  function_name = module.backend.function_name
}

# 5. Виклик модуля шлюзу API
module "api" {
  source               = "../../modules/api_gateway"
  api_name             = "${local.prefix}-http-api"
  lambda_invoke_arn    = module.backend.invoke_arn
  lambda_function_name = module.backend.function_name
}

# Вивід URL розгорнутого API для тестування
output "api_url" {
  value = module.api.api_endpoint
}