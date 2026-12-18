output "services" {
  description = "Per service: secret name/ARN and the role to annotate on the ESO ServiceAccount"
  value = {
    for name, m in module.service_secrets : name => {
      secret_name         = m.secret_name
      secret_arn          = m.secret_arn
      eso_reader_role_arn = m.reader_role_arn
      eso_service_account = m.eso_service_account
      rotated             = m.rotated
    }
  }
}
