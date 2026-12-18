# Part 2: leaked AWS access key

## What happened

- On **7 Jul 2026 at 09:12 UTC** a developer pushed the commit in `leaked-commit.diff` to a repository that was **public** on GitHub. It contains a long-lived access key (ID and secret) for the IAM user `svc-report-export` in AWS account `111122223333`. (The secret is redacted in your copy.)
- GitHub secret scanning sent an alert, but it went to a mailbox nobody reads. You learn about it on **9 Jul 2026 at 06:00 UTC**. `cloudtrail.jsonl` is the CloudTrail export for this IAM user from 4 Jul 2026 up to that moment.

## What the user is for

- `svc-report-export` is used by **report-exporter**, a nightly production job (02:00 UTC) on a VM in eu-west-1. Its public egress IP (NAT) is `192.0.2.200`. If the job fails, Finance and customer success lose their daily reports, and two enterprise customers get their contractual daily usage export late.
- The job writes daily CSV reports to `learnapp-reports-prod` and a **daily export of user accounts (name, email, country, subscription status)** to `learnapp-user-exports`.
- The key lives in the job's config file on the VM. Nobody else is supposed to use it.

## Policy attached to `svc-report-export`

```json
{
  "Version": "2012-10-17",
  "Statement": [
    { "Sid": "ReportBuckets", "Effect": "Allow",
      "Action": ["s3:ListBucket", "s3:GetObject", "s3:PutObject"],
      "Resource": ["arn:aws:s3:::learnapp-reports-prod", "arn:aws:s3:::learnapp-reports-prod/*",
                   "arn:aws:s3:::learnapp-user-exports", "arn:aws:s3:::learnapp-user-exports/*"] },
    { "Sid": "ListAll", "Effect": "Allow", "Action": "s3:ListAllMyBuckets", "Resource": "*" },
    { "Sid": "SelfManageKeysCompanyBaseline", "Effect": "Allow",
      "Action": ["iam:GetUser", "iam:ListAccessKeys", "iam:CreateAccessKey", "iam:UpdateAccessKey", "iam:DeleteAccessKey"],
      "Resource": "arn:aws:iam::111122223333:user/${aws:username}" }
  ]
}
```

## Notes

- CloudTrail S3 data events are enabled for both buckets. Field names follow the CloudTrail record format; some fields are trimmed for size.
- The company has users in the EU and the UK.
