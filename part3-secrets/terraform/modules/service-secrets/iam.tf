# IRSA role used ONLY by the service's namespaced ESO SecretStore.
# App pods run under a different ServiceAccount and have no AWS access.
resource "aws_iam_role" "reader" {
  name        = "${var.environment}-${var.service}-secrets-reader"
  description = "ESO reads ${local.secret_name} for namespace ${var.namespace}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect    = "Allow"
        Principal = { Federated = var.eks_oidc_provider_arn }
        Action    = "sts:AssumeRoleWithWebIdentity"
        Condition = {
          StringEquals = {
            "${var.eks_oidc_issuer}:aud" = "sts.amazonaws.com"
            # Exactly one ServiceAccount in one namespace; no wildcards.
            "${var.eks_oidc_issuer}:sub" = "system:serviceaccount:${var.namespace}:${local.eso_sa}"
          }
        }
      }
    ]
  })

  tags = local.tags
}

resource "aws_iam_role_policy" "reader" {
  name = "read-${var.service}-secret"
  role = aws_iam_role.reader.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "ReadThisSecretOnly"
        Effect   = "Allow"
        Action   = ["secretsmanager:GetSecretValue", "secretsmanager:DescribeSecret"]
        Resource = aws_secretsmanager_secret.this.arn # exact ARN, no wildcard
      },
      {
        Sid      = "DecryptViaSecretsManagerOnly"
        Effect   = "Allow"
        Action   = "kms:Decrypt"
        Resource = aws_kms_key.this.arn
        Condition = {
          StringEquals = { "kms:ViaService" = local.sm_via }
        }
      },
    ]
  })
}
