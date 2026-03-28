variable "lambda_arn" {
  type = string
}

variable "function_name" {
  type = string
}

# 1. Опис ресурсу (Правило на 02:00) [cite: 198]
resource "aws_cloudwatch_event_rule" "every_day" {
  name                = "archive-at-02am"
  schedule_expression = "cron(0 2 * * ? *)" # Щодня о 02:00
}

# 2. Прив'язка правила до Лямбди
resource "aws_cloudwatch_event_target" "target" {
  rule = aws_cloudwatch_event_rule.every_day.name
  arn  = var.lambda_arn
}

# 3. Дозвіл для EventBridge викликати функцію
resource "aws_lambda_permission" "allow_cloudwatch" {
  statement_id  = "AllowExecutionFromEventBridge"
  action        = "lambda:InvokeFunction"
  function_name = var.function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.every_day.arn
}