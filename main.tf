terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.4"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

provider "aws" {
  region            = var.aws_region
  s3_use_path_style = true
}

# -----------------------------------------------------------------------------
# Variables
# -----------------------------------------------------------------------------

variable "aws_region" {
  description = "AWS region to deploy the Food Delivery App resources into (matches app.py)."
  type        = string
  default     = "ap-south-1"
}

variable "project_name" {
  description = "Prefix used for naming AWS resources."
  type        = string
  default     = "foodie-express"
}

variable "sqs_queue_name" {
  description = "Name of the SQS queue for incoming food orders."
  type        = string
  default     = "food-orders-queue"
}

variable "dynamodb_table_name" {
  description = "Name of the DynamoDB table storing orders."
  type        = string
  default     = "food-orders"
}

variable "sns_topic_name" {
  description = "Name of the SNS topic for order confirmation notifications."
  type        = string
  default     = "food-orders-notifications"
}

variable "notification_email" {
  description = "Optional email address to subscribe to SNS order notifications. Leave empty to skip."
  type        = string
  default     = ""
}

variable "lambda_runtime" {
  description = "Python runtime for the order processor Lambda function."
  type        = string
  default     = "python3.12"
}

variable "order_ready_delay_seconds" {
  description = "Seconds to wait after Order Accepted before sending the Ready & On the Way email."
  type        = number
  default     = 60
}

data "aws_caller_identity" "current" {}

locals {
  state_machine_name = "${var.project_name}-order-ready-timer"
  state_machine_arn  = "arn:aws:states:${var.aws_region}:${data.aws_caller_identity.current.account_id}:stateMachine:${local.state_machine_name}"
}

# -----------------------------------------------------------------------------
# SQS Queue (Receives orders from Flask app.py)
# -----------------------------------------------------------------------------

resource "aws_sqs_queue" "food_orders" {
  name                       = var.sqs_queue_name
  visibility_timeout_seconds = 90
  message_retention_seconds  = 345600

  tags = {
    Project = var.project_name
  }
}

# -----------------------------------------------------------------------------
# DynamoDB Table (Stores processed orders from lambda_function.py)
# -----------------------------------------------------------------------------

resource "aws_dynamodb_table" "orders" {
  name         = var.dynamodb_table_name
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "order_id"

  attribute {
    name = "order_id"
    type = "S"
  }

  tags = {
    Project = var.project_name
  }
}

# -----------------------------------------------------------------------------
# SNS Topic & Optional Email Subscription
# -----------------------------------------------------------------------------

resource "aws_sns_topic" "order_notifications" {
  name = var.sns_topic_name

  tags = {
    Project = var.project_name
  }
}

resource "aws_sns_topic_subscription" "email" {
  count     = var.notification_email != "" ? 1 : 0
  topic_arn = aws_sns_topic.order_notifications.arn
  protocol  = "email"
  endpoint  = var.notification_email
}

# -----------------------------------------------------------------------------
# IAM Role & Least-Privilege Policy for Lambda
# -----------------------------------------------------------------------------

data "aws_iam_policy_document" "lambda_assume_role" {
  statement {
    effect = "Allow"

    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }

    actions = ["sts:AssumeRole"]
  }
}

resource "aws_iam_role" "lambda_exec" {
  name               = "${var.project_name}-lambda-role"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume_role.json

  tags = {
    Project = var.project_name
  }
}

resource "aws_iam_role_policy_attachment" "lambda_basic_logs" {
  role       = aws_iam_role.lambda_exec.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

data "aws_iam_policy_document" "lambda_permissions" {
  statement {
    sid    = "SQSAccess"
    effect = "Allow"
    actions = [
      "sqs:ReceiveMessage",
      "sqs:DeleteMessage",
      "sqs:GetQueueAttributes",
    ]
    resources = [aws_sqs_queue.food_orders.arn]
  }

  statement {
    sid    = "DynamoDBAccess"
    effect = "Allow"
    actions = [
      "dynamodb:PutItem",
      "dynamodb:GetItem",
      "dynamodb:UpdateItem",
    ]
    resources = [aws_dynamodb_table.orders.arn]
  }

  statement {
    sid       = "SNSPublishAccess"
    effect    = "Allow"
    actions   = ["sns:Publish"]
    resources = [aws_sns_topic.order_notifications.arn]
  }

  statement {
    sid       = "StepFunctionsStartExecution"
    effect    = "Allow"
    actions   = ["states:StartExecution"]
    resources = [local.state_machine_arn]
  }
}

resource "aws_iam_role_policy" "lambda_permissions" {
  name   = "${var.project_name}-lambda-permissions"
  role   = aws_iam_role.lambda_exec.id
  policy = data.aws_iam_policy_document.lambda_permissions.json
}

# -----------------------------------------------------------------------------
# AWS Lambda Function & SQS Trigger
# -----------------------------------------------------------------------------

data "archive_file" "lambda_zip" {
  type        = "zip"
  source_file = "${path.module}/lambda_function.py"
  output_path = "${path.module}/build/lambda_function.zip"
}

resource "aws_lambda_function" "order_processor" {
  function_name    = "${var.project_name}-order-processor"
  role             = aws_iam_role.lambda_exec.arn
  handler          = "lambda_function.lambda_handler"
  runtime          = var.lambda_runtime
  filename         = data.archive_file.lambda_zip.output_path
  source_code_hash = data.archive_file.lambda_zip.output_base64sha256
  timeout          = 15

  environment {
    variables = {
      TABLE_NAME        = aws_dynamodb_table.orders.name
      SNS_TOPIC_ARN     = aws_sns_topic.order_notifications.arn
      STATE_MACHINE_ARN = local.state_machine_arn
    }
  }

  tags = {
    Project = var.project_name
  }
}

resource "aws_lambda_event_source_mapping" "sqs_trigger" {
  event_source_arn = aws_sqs_queue.food_orders.arn
  function_name    = aws_lambda_function.order_processor.arn
  batch_size       = 10
}

# -----------------------------------------------------------------------------
# AWS Step Functions Timer (Waits, then triggers Ready & On the Way email)
# -----------------------------------------------------------------------------

data "aws_iam_policy_document" "sfn_assume_role" {
  statement {
    effect = "Allow"

    principals {
      type        = "Service"
      identifiers = ["states.amazonaws.com"]
    }

    actions = ["sts:AssumeRole"]
  }
}

resource "aws_iam_role" "sfn_exec" {
  name               = "${var.project_name}-sfn-role"
  assume_role_policy = data.aws_iam_policy_document.sfn_assume_role.json

  tags = {
    Project = var.project_name
  }
}

data "aws_iam_policy_document" "sfn_invoke_lambda" {
  statement {
    effect    = "Allow"
    actions   = ["lambda:InvokeFunction"]
    resources = [aws_lambda_function.order_processor.arn]
  }
}

resource "aws_iam_role_policy" "sfn_invoke_lambda" {
  name   = "${var.project_name}-sfn-invoke-lambda"
  role   = aws_iam_role.sfn_exec.id
  policy = data.aws_iam_policy_document.sfn_invoke_lambda.json
}

resource "aws_sfn_state_machine" "order_ready_timer" {
  name     = local.state_machine_name
  role_arn = aws_iam_role.sfn_exec.arn

  definition = jsonencode({
    Comment = "Wait before notifying customer that the order is ready and on the way."
    StartAt = "WaitForOrderReady"
    States = {
      WaitForOrderReady = {
        Type    = "Wait"
        Seconds = var.order_ready_delay_seconds
        Next    = "NotifyOrderOnTheWay"
      }
      NotifyOrderOnTheWay = {
        Type     = "Task"
        Resource = aws_lambda_function.order_processor.arn
        End      = true
      }
    }
  })

  tags = {
    Project = var.project_name
  }
}

# -----------------------------------------------------------------------------
# S3 Static Website Hosting for Standalone Frontend (frontend/)
# -----------------------------------------------------------------------------

resource "random_id" "bucket_suffix" {
  byte_length = 4
}

resource "aws_s3_bucket" "frontend" {
  bucket        = "${var.project_name}-frontend-${random_id.bucket_suffix.hex}"
  force_destroy = true

  tags = {
    Project = var.project_name
  }
}

resource "aws_s3_bucket_website_configuration" "frontend" {
  bucket = aws_s3_bucket.frontend.id

  index_document {
    suffix = "index.html"
  }

  error_document {
    key = "index.html"
  }
}

resource "aws_s3_bucket_public_access_block" "frontend" {
  bucket = aws_s3_bucket.frontend.id

  block_public_acls       = false
  block_public_policy     = false
  ignore_public_acls      = false
  restrict_public_buckets = false
}

data "aws_iam_policy_document" "frontend_public_read" {
  statement {
    sid     = "PublicReadGetObject"
    effect  = "Allow"
    actions = ["s3:GetObject"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    resources = ["${aws_s3_bucket.frontend.arn}/*"]
  }
}

resource "aws_s3_bucket_policy" "frontend_public_read" {
  bucket     = aws_s3_bucket.frontend.id
  policy     = data.aws_iam_policy_document.frontend_public_read.json
  depends_on = [aws_s3_bucket_public_access_block.frontend]
}

locals {
  frontend_files = {
    for f in fileset("${path.module}/frontend", "**/*") :
    f => f if f != "README.md"
  }

  mime_types = {
    ".html" = "text/html; charset=utf-8"
    ".css"  = "text/css; charset=utf-8"
    ".js"   = "application/javascript; charset=utf-8"
    ".png"  = "image/png"
    ".jpg"  = "image/jpeg"
    ".jpeg" = "image/jpeg"
    ".svg"  = "image/svg+xml"
    ".ico"  = "image/x-icon"
    ".json" = "application/json"
  }
}

resource "aws_s3_object" "frontend_files" {
  for_each = local.frontend_files

  bucket       = aws_s3_bucket.frontend.id
  key          = each.value
  source       = "${path.module}/frontend/${each.value}"
  etag         = filemd5("${path.module}/frontend/${each.value}")
  content_type = lookup(local.mime_types, try(regex("\\.[^.]+$", each.value), ""), "application/octet-stream")
}

# -----------------------------------------------------------------------------
# Outputs
# -----------------------------------------------------------------------------

output "sqs_queue_url" {
  description = "SQS Queue URL to configure in app.py (QUEUE_URL)."
  value       = aws_sqs_queue.food_orders.url
}

output "sqs_queue_arn" {
  description = "ARN of the SQS order queue."
  value       = aws_sqs_queue.food_orders.arn
}

output "dynamodb_table_name" {
  description = "Name of the DynamoDB orders table."
  value       = aws_dynamodb_table.orders.name
}

output "sns_topic_arn" {
  description = "ARN of the SNS order notification topic."
  value       = aws_sns_topic.order_notifications.arn
}

output "lambda_function_name" {
  description = "Name of the deployed order processor Lambda function."
  value       = aws_lambda_function.order_processor.function_name
}

output "frontend_bucket_name" {
  description = "S3 bucket name hosting the standalone frontend."
  value       = aws_s3_bucket.frontend.bucket
}

output "frontend_website_url" {
  description = "Public S3 static website URL for the standalone frontend."
  value       = "http://${aws_s3_bucket_website_configuration.frontend.website_endpoint}"
}

output "step_function_arn" {
  description = "ARN of the Step Functions state machine that schedules the Ready & On the Way email."
  value       = aws_sfn_state_machine.order_ready_timer.arn
}
