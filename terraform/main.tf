# IAM change alerts, written as code.
# Not deployed. Terraform is not installed here, this file is only scanned with Checkov.
# It assumes a CloudTrail trail already sends its logs to this log group.

terraform {
  required_providers {
    aws = {
      source = "hashicorp/aws"
    }
  }
}

provider "aws" {
  region = "eu-north-1"
}

variable "alert_email" {
  type        = string
  description = "Email address that receives the alerts"
}

locals {
  iam_events = [
    "CreateUser", "DeleteUser", "CreateAccessKey",
    "CreateRole", "DeleteRole",
    "AttachUserPolicy", "AttachRolePolicy", "AttachGroupPolicy",
    "DetachUserPolicy", "DetachRolePolicy", "DetachGroupPolicy",
    "PutUserPolicy", "PutRolePolicy", "PutGroupPolicy",
    "CreatePolicy", "CreatePolicyVersion"
  ]

  filter_pattern = "{ ($.eventSource = \"iam.amazonaws.com\") && (${join(" || ", [for e in local.iam_events : "($.eventName = \"${e}\")"])}) }"
}

resource "aws_cloudwatch_log_group" "cloudtrail" {
    #checkov:skip=CKV_AWS_338:30 days is enough for alerting and keeps cost down
#checkov:skip=CKV_AWS_158:A customer KMS key adds cost, left out on purpose in this lab
  name              = "cloudtrail-management-events"
  retention_in_days = 30
}

resource "aws_cloudwatch_log_metric_filter" "iam_changes" {
  name           = "iam-changes"
  log_group_name = aws_cloudwatch_log_group.cloudtrail.name
  pattern        = local.filter_pattern

  metric_transformation {
    name      = "IAMChanges"
    namespace = "SecurityAlerts"
    value     = "1"
  }
}

resource "aws_sns_topic" "alerts" {
    #checkov:skip=CKV_AWS_26:Needs a customer KMS key whose policy lets CloudWatch publish, left out on purpose
  name = "security-alerts"
}

resource "aws_sns_topic_subscription" "email" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

resource "aws_cloudwatch_metric_alarm" "iam_changes" {
  alarm_name          = "iam-changes-alarm"
  namespace           = "SecurityAlerts"
  metric_name         = "IAMChanges"
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.alerts.arn]
}
