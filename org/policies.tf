# Act 1 — THE PAVEMENT
#
# Org-wide security guardrails as code. Each constraint closes a class of
# misconfiguration at the organization boundary: insecure states are not
# forbidden by a policy document — they are unrepresentable in the platform.
# Secure-by-default, enforced at the root, inherited by every project the
# factory ever vends.

locals {
  org = "organizations/${var.org_id}"
}

# ── Identity governance ──────────────────────────────────────────────

# Threat: exported service-account keys are the #1 GCP credential-theft
# vector — a bearer credential that never expires. This org has zero of
# them by construction; deployment identity is Workload Identity
# Federation (see wif.tf). This constraint *prevents* the exact event our
# sister repo CloudCanary *detects*: prevention for the known, detection
# for the drift.
resource "google_org_policy_policy" "disable_sa_key_creation" {
  name   = "${local.org}/policies/iam.disableServiceAccountKeyCreation"
  parent = local.org

  spec {
    rules {
      enforce = "TRUE"
    }
  }
}

# Threat: default service accounts are auto-granted project Editor,
# handing broad write access to every workload that never asked for it.
# Least privilege starts by not granting privilege.
resource "google_org_policy_policy" "no_default_sa_grants" {
  name   = "${local.org}/policies/iam.automaticIamGrantsForDefaultServiceAccounts"
  parent = local.org

  spec {
    rules {
      enforce = "TRUE"
    }
  }
}

# Threat: IAM grants to identities outside this organization (personal
# accounts, ex-contractors, typos). Restricts policy members to this
# directory. Grants to allUsers/allAuthenticatedUsers are also blocked —
# intentional; the demo workload is IAP-fronted, never public.
resource "google_org_policy_policy" "domain_restricted_sharing" {
  name   = "${local.org}/policies/iam.allowedPolicyMemberDomains"
  parent = local.org

  spec {
    rules {
      values {
        allowed_values = [var.directory_customer_id]
      }
    }
  }
}

# ── Network posture ──────────────────────────────────────────────────

# Threat: the auto-created default VPC ships permissive firewall rules
# into every new project. The project factory vends networkless projects;
# teams add networks deliberately.
resource "google_org_policy_policy" "skip_default_network" {
  name   = "${local.org}/policies/compute.skipDefaultNetworkCreation"
  parent = local.org

  spec {
    rules {
      enforce = "TRUE"
    }
  }
}

# Threat: VMs with public IPs are internet-scannable within minutes of
# boot. Ingress in this org happens through identity-checked front doors
# (IAP), not open ports.
resource "google_org_policy_policy" "no_vm_external_ip" {
  name   = "${local.org}/policies/compute.vmExternalIpAccess"
  parent = local.org

  spec {
    rules {
      deny_all = "TRUE"
    }
  }
}

# ── Data plane ───────────────────────────────────────────────────────

# Threat: per-object ACLs create unauditable permission sprawl — the root
# cause of most public-bucket incidents. Uniform bucket-level access
# makes IAM the single source of truth for storage.
resource "google_org_policy_policy" "uniform_bucket_access" {
  name   = "${local.org}/policies/storage.uniformBucketLevelAccess"
  parent = local.org

  spec {
    rules {
      enforce = "TRUE"
    }
  }
}

# Threat: databases with public IPs. There is no legitimate reason for
# one in this org; private connectivity or nothing.
resource "google_org_policy_policy" "no_public_sql" {
  name   = "${local.org}/policies/sql.restrictPublicIp"
  parent = local.org

  spec {
    rules {
      enforce = "TRUE"
    }
  }
}



