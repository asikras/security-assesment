# Only for services listed in rotated_databases (platform-owned).
# AWS-published alternating-users rotation Lambda for PostgreSQL, pinned. Each rotation sets
# a new password on the user that is NOT current (<user> <-> <user>_clone) and flips
# AWSCURRENT, so the previous credential keeps working for one more period while pods restart.
resource "aws_serverlessapplicationrepository_cloudformation_stack" "rotation" {
  count = local.rotated ? 1 : 0

  name             = local.rotation_fn
  application_id   = "arn:aws:serverlessrepo:us-east-1:297356227824:applications/SecretsManagerRDSPostgreSQLRotationMultiUser"
  semantic_version = "1.1.759"
  capabilities     = ["CAPABILITY_IAM", "CAPABILITY_RESOURCE_POLICY"]

  parameters = {
    functionName          = local.rotation_fn
    endpoint              = "https://${local.sm_via}"
    vpcSubnetIds          = join(",", var.rotation_subnet_ids)
    vpcSecurityGroupIds   = join(",", var.rotation_security_group_ids)
    kmsKeyArn             = aws_kms_key.this.arn     # scopes the Lambda role to this key
    masterSecretArn       = var.db.master_secret_arn # and to this master secret
    masterSecretKmsKeyArn = var.db.master_secret_kms_key_arn
    excludeCharacters     = "/@\"'\\:;?&%#$`{}[]<>|~ "
  }

  tags = local.tags
}

# Needed to name the Lambda's execution role in the key and secret policies.
data "aws_lambda_function" "rotation" {
  count = local.rotated ? 1 : 0

  function_name = local.rotation_fn
  depends_on    = [aws_serverlessapplicationrepository_cloudformation_stack.rotation]
}

resource "aws_secretsmanager_secret_rotation" "this" {
  count = local.rotated ? 1 : 0

  secret_id           = aws_secretsmanager_secret.this.id
  rotation_lambda_arn = aws_serverlessapplicationrepository_cloudformation_stack.rotation[0].outputs["RotationLambdaARN"]

  # The Lambda first checks that AWSCURRENT can log in, so the DB user must be
  # bootstrapped with the seed first (ROTATION.md step 2), then rotation is triggered by hand.
  rotate_immediately = false

  rotation_rules {
    schedule_expression = "rate(${var.db.rotation_days} days)"
  }

  depends_on = [
    aws_secretsmanager_secret_version.seed,
    aws_secretsmanager_secret_policy.this,
  ]
}
