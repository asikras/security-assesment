# One secret per service: prod/<service>/app, or prod/<service>/db when rotated.
resource "aws_secretsmanager_secret" "this" {
  name                    = local.secret_name
  description             = local.rotated ? "${var.service} Postgres credentials (alternating-users rotation)" : "${var.service} application secret"
  kms_key_id              = aws_kms_key.this.arn
  recovery_window_in_days = 30
  tags                    = local.tags
}

# Ephemeral: generated during apply, never written to plan or state.
ephemeral "random_password" "this" {
  length           = 32
  special          = true
  override_special = "!*-_=+" # avoid characters that break libpq URLs or shells
}

# Write-only: Terraform sends the value once and keeps nothing.
#   plain service   -> {"password": "<random>"}
#   rotated service -> the JSON the AWS alternating-users Lambda expects; rotation replaces the seed.
resource "aws_secretsmanager_secret_version" "seed" {
  secret_id = aws_secretsmanager_secret.this.id

  # Each branch is encoded separately: the two objects have different shapes.
  secret_string_wo = local.rotated ? jsonencode({
    engine    = "postgres"
    host      = var.db.host
    port      = var.db.port
    dbname    = var.db.dbname
    username  = var.db.username
    password  = ephemeral.random_password.this.result
    masterarn = var.db.master_secret_arn
    }) : jsonencode({
    password = ephemeral.random_password.this.result
  })
  secret_string_wo_version = 1

  lifecycle {
    ignore_changes = [version_stages] # rotation moves AWSCURRENT; not drift
  }

  depends_on = [aws_kms_key_policy.this]
}

# Resource policy: even account admins with secretsmanager:* cannot read or overwrite the value.
resource "aws_secretsmanager_secret_policy" "this" {
  secret_arn = aws_secretsmanager_secret.this.arn

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "DenyReadExceptReaders"
        Effect    = "Deny"
        Principal = "*"
        Action    = "secretsmanager:GetSecretValue"
        Resource  = "*"
        Condition = {
          ArnNotEquals = {
            "aws:PrincipalArn" = concat([aws_iam_role.reader.arn, var.terraform_role_arn], local.rotation_role)
          }
        }
      },
      {
        Sid       = "DenyWriteExceptOwners"
        Effect    = "Deny"
        Principal = "*"
        Action = [
          "secretsmanager:PutSecretValue",
          "secretsmanager:UpdateSecretVersionStage",
          "secretsmanager:RotateSecret",
          "secretsmanager:CancelRotateSecret",
        ]
        Resource = "*"
        Condition = {
          ArnNotEquals = {
            "aws:PrincipalArn" = concat([var.terraform_role_arn], local.rotation_role)
          }
        }
      },
    ]
  })
}
