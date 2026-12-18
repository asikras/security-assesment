# ---------------------------------------------------------------------------
# THE FILE DEVELOPERS EDIT: add your service name, open a PR. That's it.
#
# Each service gets:
#   - Secrets Manager secret  prod/<service>/app  with a random 32-char password
#     (generated at apply, never in Terraform state or git)
#   - its own KMS key
#   - an IRSA role that only ESO in the service's namespace can use to read it
# ---------------------------------------------------------------------------

services = [
  "orders-api",
  "payments",
]
