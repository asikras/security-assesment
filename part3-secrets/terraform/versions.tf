terraform {
  # 1.11+ is required for write-only arguments (secret_string_wo) and ephemeral resources,
  # so the generated DB password never lands in plan or state.
  required_version = ">= 1.11"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.7" # 3.7 adds the ephemeral random_password
    }
  }
}

provider "aws" {
  region = var.region
}
