# Act 3 — separate Terraform root with its own state prefix
# (workloads-demo), so `terraform destroy` of the workload layer can
# never touch the org layer. Backend supplied at init time, same bucket.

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

provider "google" {}
