variable "service" { type = string }
variable "namespace" { type = string }

variable "db" {
  description = "Set for services whose secret is a rotated Postgres credential; null = plain random password"
  type = object({
    host                      = string
    port                      = number
    dbname                    = string
    username                  = string
    master_secret_arn         = string
    master_secret_kms_key_arn = string
    rotation_days             = number
  })
  default = null
}

variable "environment" { type = string }
variable "region" { type = string }
variable "account_id" { type = string }
variable "eks_oidc_provider_arn" { type = string }
variable "eks_oidc_issuer" { type = string }
variable "terraform_role_arn" { type = string }
variable "rotation_subnet_ids" { type = list(string) }
variable "rotation_security_group_ids" { type = list(string) }
