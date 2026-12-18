locals {
  rotated     = var.db != null
  secret_name = "${var.environment}/${var.service}/${local.rotated ? "db" : "app"}"
  # Secrets Manager appends "-XXXXXX" to the ARN; the pattern matches only this secret.
  secret_arn_pattern = "arn:aws:secretsmanager:${var.region}:${var.account_id}:secret:${local.secret_name}-??????"
  sm_via             = "secretsmanager.${var.region}.amazonaws.com"
  eso_sa             = "${var.service}-secrets-reader"
  rotation_fn        = "${var.service}-db-rotation"

  # Principals allowed to read the value. The rotation Lambda only exists for rotated secrets.
  rotation_role = local.rotated ? [data.aws_lambda_function.rotation[0].role] : []

  tags = {
    service     = var.service
    environment = var.environment
    managed-by  = "terraform"
  }
}
