# paved-org / org layer — provider + state configuration
# State bucket/prefix are supplied at init time via -backend-config=backend.hcl
# (gitignored), keeping real identifiers out of the public repo.

terraform {
  required_version = ">= 1.7"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }

  backend "gcs" {}
}

provider "google" {
  # No default project: this layer manages org-scoped resources.
}
