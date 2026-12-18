output "secret_name" {
  value = aws_secretsmanager_secret.this.name
}

output "secret_arn" {
  value = aws_secretsmanager_secret.this.arn
}

output "reader_role_arn" {
  value = aws_iam_role.reader.arn
}

output "eso_service_account" {
  value = "${var.namespace}/${local.eso_sa}"
}

output "kms_key_arn" {
  value = aws_kms_key.this.arn
}

output "rotated" {
  value = local.rotated
}
