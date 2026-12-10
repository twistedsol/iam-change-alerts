# IAM change alerts

An email alert that fires when someone creates or deletes IAM users and roles, creates access keys, or changes policies in my AWS account.

## Why

IAM changes are how attackers keep access (a new user, a new access key, an admin policy attached). Catching them quickly matters more than almost any other alert.

## How it works

CloudTrail (multi-region trail) -> CloudWatch Logs -> metric filter `iam-changes` -> alarm `iam-changes-alarm` -> SNS topic `security-alerts` -> email

| Piece | Setting |
|---|---|
| Region | eu-north-1 (Stockholm) |
| Trail | `management-events`, multi-region, sends logs to CloudWatch Logs |
| Log group | `cloudtrail-management-events`, 1 month retention |
| Metric | namespace `SecurityAlerts`, name `IAMChanges` |
| Alarm | Sum >= 1 in 5 minutes, missing data treated as good |
| Notification | SNS topic `security-alerts` (email) |

The filter matches these IAM events: CreateUser, DeleteUser, CreateAccessKey, CreateRole, DeleteRole, Attach/Detach policy, Put policy, CreatePolicy and CreatePolicyVersion.

## Why not EventBridge?

IAM is a global service and its events only reach EventBridge in us-east-1. My AWS free plan is locked to eu-north-1, so I used a multi-region CloudTrail trail with CloudWatch Logs instead. It works in the home region.

## Test

I created an IAM user called `alert-test-user`. About 10 minutes later the alarm went to In alarm and the email arrived. I then deleted the test user.

## What I learned

- A free-plan AWS account can only use its home region, so design around it.
- A custom metric does not show in the metric search until the filter counts its first event. Create the alarm from the metric filter's Create alarm button.
- Paste the filter pattern into the Filter pattern box, not the test box or Field selection criteria.
- Treat missing data as good for event alarms, otherwise the alarm sits in a "no data" state between events.
- This alarm is slower than EventBridge (minutes, not seconds).

## The same thing as code

The setup is also written in Terraform: [terraform/main.tf](terraform/main.tf). It defines the log group, the metric filter, the alarm, the SNS topic and the email subscription. The list of IAM events is one list, so adding an event is one line.

I did not deploy it, and Terraform is not installed on my PC. Checkov could read the file, but I have not run `terraform validate`. I scanned it with Checkov:

```
py -3.13 -m checkov.main -d terraform --framework terraform
```

Result: 3 passed, 0 failed, 3 skipped on purpose.

| Skipped check | Why |
|---|---|
| CKV_AWS_338 (keep logs 1 year) | 30 days is enough for alerting and keeps cost down |
| CKV_AWS_158 (encrypt the log group with KMS) | A customer KMS key adds cost, left out on purpose |
| CKV_AWS_26 (encrypt the SNS topic) | An alarm cannot publish to a topic encrypted with the default AWS key, so it needs a customer key with a policy that allows CloudWatch. Left out on purpose |

The skips are written in the code as `#checkov:skip` comments, so the reason sits next to the resource. Unlike the `--skip-check` flag, these checks still run and show up as "Skipped".

## Next ideas

- Add root account usage and console login without MFA as more filters.
