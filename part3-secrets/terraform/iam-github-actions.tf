# CI access to AWS without long-lived keys: GitHub OIDC -> short-lived STS session.
# Replaces IAM user gha-deploy (ecr:* and secretsmanager:* on *).
#
# CI can only push images. It cannot read any secret, decrypt anything or touch the
# cluster: Argo CD deploys from git, ESO delivers secrets.

# If the account already has this provider, import it instead of creating a second one.
resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
  # AWS validates GitHub tokens against its own trusted CAs; the thumbprints are only
  # here because some 5.x provider versions still require the argument.
  thumbprint_list = [
    "6938fd4d98bab03faadb97b34396831e3780aea1",
    "1c58a3a8518e8759bf075b76b750d4f2df264fcd",
  ]
}

resource "aws_iam_role" "gha_ecr_publish" {
  name                 = "gha-ecr-publish"
  description          = "GitHub Actions in ${var.github_repo}, environment ${var.github_publish_environment}: push service images to ECR"
  max_session_duration = 3600

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect    = "Allow"
        Principal = { Federated = aws_iam_openid_connect_provider.github.arn }
        Action    = "sts:AssumeRoleWithWebIdentity"
        Condition = {
          StringEquals = {
            "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
            # Exact match, no wildcard. Only jobs that declare this environment get this sub,
            # and the environment only admits the main branch. PRs, forks, other branches and
            # other repos get a different sub and are refused.
            "token.actions.githubusercontent.com:sub" = "repo:${var.github_repo}:environment:${var.github_publish_environment}"
          }
        }
      }
    ]
  })
}

resource "aws_iam_role_policy" "gha_ecr_publish" {
  name = "push-service-images"
  role = aws_iam_role.gha_ecr_publish.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        # This action has no resource-level scoping; AWS requires "*".
        Sid      = "EcrLogin"
        Effect   = "Allow"
        Action   = "ecr:GetAuthorizationToken"
        Resource = "*"
      },
      {
        # Push (and the layer reads docker needs) to the repositories of known services only.
        # No ecr:Delete*, no Set*Policy, no lifecycle changes. Tags are immutable on the repos.
        Sid    = "PushServiceImages"
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:InitiateLayerUpload",
          "ecr:UploadLayerPart",
          "ecr:CompleteLayerUpload",
          "ecr:PutImage",
          "ecr:BatchGetImage",
          "ecr:GetDownloadUrlForLayer",
        ]
        Resource = [
          for name in var.services :
          "arn:aws:ecr:${var.region}:${var.account_id}:repository/${name}"
        ]
      },
    ]
  })
}

output "gha_ecr_publish_role_arn" {
  description = "Set as repository variable AWS_PUBLISH_ROLE_ARN (not a secret)"
  value       = aws_iam_role.gha_ecr_publish.arn
}
