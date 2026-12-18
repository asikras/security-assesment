# One key per service: an independent second gate next to IAM, and CloudTrail
# Decrypt events show exactly which service's secret was used.
resource "aws_kms_key" "this" {
  description             = "${var.service} secrets (${var.environment})"
  enable_key_rotation     = true
  deletion_window_in_days = 30
  tags                    = local.tags
}

resource "aws_kms_alias" "this" {
  name          = "alias/${var.environment}-${var.service}-secrets"
  target_key_id = aws_kms_key.this.key_id
}

# Separate resource: it names the rotation Lambda role, which exists only after the
# rotation stack, and that stack needs the key ARN. Splitting avoids a cycle.
# No "root kms:*": IAM policies alone can never grant use of this key.
resource "aws_kms_key_policy" "this" {
  key_id = aws_kms_key.this.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [
        {
          # Manage the key, never use it for crypto. Also prevents lockout.
          Sid       = "KeyAdministration"
          Effect    = "Allow"
          Principal = { AWS = var.terraform_role_arn }
          Action = [
            "kms:Describe*", "kms:Get*", "kms:List*",
            "kms:PutKeyPolicy", "kms:UpdateKeyDescription",
            "kms:EnableKeyRotation", "kms:DisableKeyRotation",
            "kms:CreateAlias", "kms:UpdateAlias", "kms:DeleteAlias",
            "kms:TagResource", "kms:UntagResource",
            "kms:EnableKey", "kms:DisableKey",
            "kms:ScheduleKeyDeletion", "kms:CancelKeyDeletion",
          ]
          Resource = "*" # in a key policy "*" means this key only
        },
        {
          # Terraform writes the seed and refreshes the version (the provider calls
          # GetSecretValue but stores nothing). Only via Secrets Manager, only this secret.
          Sid       = "TerraformSeedsSecret"
          Effect    = "Allow"
          Principal = { AWS = var.terraform_role_arn }
          Action    = ["kms:GenerateDataKey", "kms:Decrypt"]
          Resource  = "*"
          Condition = {
            StringEquals = { "kms:ViaService" = local.sm_via }
            StringLike   = { "kms:EncryptionContext:SecretARN" = local.secret_arn_pattern }
          }
        },
        {
          # ESO reads: decrypt only.
          Sid       = "EsoReaderDecrypt"
          Effect    = "Allow"
          Principal = { AWS = aws_iam_role.reader.arn }
          Action    = "kms:Decrypt"
          Resource  = "*"
          Condition = {
            StringEquals = { "kms:ViaService" = local.sm_via }
            StringLike   = { "kms:EncryptionContext:SecretARN" = local.secret_arn_pattern }
          }
        },
      ],
      local.rotated ? [
        {
          # Rotation Lambda reads the current value and writes the pending one.
          Sid       = "RotationLambda"
          Effect    = "Allow"
          Principal = { AWS = local.rotation_role }
          Action    = ["kms:Decrypt", "kms:GenerateDataKey"]
          Resource  = "*"
          Condition = {
            StringEquals = { "kms:ViaService" = local.sm_via }
            StringLike   = { "kms:EncryptionContext:SecretARN" = local.secret_arn_pattern }
          }
        },
      ] : [],
    )
  })
}
