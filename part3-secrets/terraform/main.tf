# One module instance per service name in services.auto.tfvars.
module "service_secrets" {
  source   = "./modules/service-secrets"
  for_each = toset(var.services)

  service   = each.key
  namespace = lookup(var.namespace_overrides, each.key, each.key)
  db        = lookup(var.rotated_databases, each.key, null) # null = plain random password

  environment                 = var.environment
  region                      = var.region
  account_id                  = var.account_id
  eks_oidc_provider_arn       = var.eks_oidc_provider_arn
  eks_oidc_issuer             = var.eks_oidc_issuer
  terraform_role_arn          = var.terraform_role_arn
  rotation_subnet_ids         = var.rotation_subnet_ids
  rotation_security_group_ids = var.rotation_security_group_ids
}

check "rotated_databases_are_services" {
  assert {
    condition     = alltrue([for k in keys(var.rotated_databases) : contains(var.services, k)])
    error_message = "Every key in rotated_databases must also be listed in services."
  }
}
