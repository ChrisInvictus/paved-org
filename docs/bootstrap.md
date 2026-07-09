# Bootstrap: from bare domain to paved org

Everything in this repo deploys through the pipeline — except the pipeline's own foundations, which have to be bootstrapped once by a human. This guide is that bootstrap, written so a first-time GCP user can follow it, including the traps. Budget an afternoon; the traps are real.

**You need:** a domain you control (with access to its DNS), a Google account for the free trial, a GitHub account, and a browser. Everything else runs in Cloud Shell.

## 0. Two identities, two jobs

This build uses two Google identities, and confusing them is the root of most bootstrap pain:

- **A personal Google account** owns the free-trial **billing account** ($300 credit). That is all it does.
- **A Cloud Identity admin user** (`admin@your-domain`) — created in step 2 — owns the **organization** and everything built in it.

They are bridged by exactly one IAM grant (step 4). Keep them in separate browser profiles.

## 1. GCP free trial

Activate the $300 trial on the personal account at console.cloud.google.com. Requires a card; nothing charges while credits last. Ignore the auto-created "My First Project."

## 2. Cloud Identity Free — the three wrong doors

Org policies require an Organization resource; an Organization requires Cloud Identity (or Workspace) on a verified domain. Getting to the **free** Cloud Identity signup is unreasonably hard, because three similarly named or adjacent products sit in the way:

> **Trap 1 — Identity Platform.** A CIAM product for adding login to your own apps. Completely unrelated. If the page says "customer identity," leave.
>
> **Trap 2 — Cloud Identity Premium.** The signup flow loves to route here (`sku=identitypremium` in the URL): a 14-day trial, then $7.20/user/month. If you land on it, edit the URL parameter to `sku=identitybasic`. The free flow never asks for payment details — a card prompt means you're in the wrong flow.
>
> **Trap 3 — the Cloud Setup wizard's express org.** The console's "Set up your organization" checklist can mint an organization derived from your *personal* account (e.g. `yourname-org`) before you've entered a domain at all, and offers to deploy its own resource hierarchy and policies. Do not deploy anything from the wizard. A stray empty org is harmless clutter; wizard-deployed resources are the click-ops this repo exists to replace.

The direct front door: `workspace.google.com/gcpidentity/signup?sku=identitybasic`. Create the admin user (`admin@your-domain`), then verify the domain via the TXT record Google provides (in Cloudflare: DNS → Records → Add → Type `TXT`, Name `@`, Content = the `google-site-verification=...` string).

> **Trap 4 — "This domain name is already in use."** If any earlier attempt reached a "Create a username" screen, the account already exists — that screen creates it immediately, before domain verification. Recover it: sign in at admin.google.com with that username (password recovery goes to the contact email you gave), finish domain verification, and if it's on a Premium trial, downgrade: Admin console → Billing → Subscriptions → switch to Cloud Identity **Free**. If you genuinely can't identify the holding account, Google's domain-reset flow proves ownership via a generated CNAME record (set it to DNS-only in Cloudflare) and releases the claim.

> **If you ride a Premium trial instead of downgrading immediately:** set a reminder well before day 14. With no payment method, an expiring Premium trial **suspends the directory — taking your admin user and the organization down with it.** Downgrading to Free keeps everything alive at $0 forever.

Enable 2FA on the admin user before doing anything else with it.

## 3. Materialize the organization

Sign in to console.cloud.google.com as the admin user and accept the terms. The Organization resource is created automatically on first touch. Dismiss any offer to start a (second) free trial on this account — billing lives on the personal account. Verify:

```bash
gcloud organizations list
# DISPLAY_NAME     ID              DIRECTORY_CUSTOMER_ID
# your-domain      123456789012    C0abc12de
```

Note the numeric **org ID** and the **directory customer ID**; they're inputs to everything below.

> Cloud Shell on a brand-new Cloud Identity account may spam `Regional Access Boundary HTTP request failed ... 404` between real output lines. It's benign telemetry noise; read past it.

## 4. Bridge the money

As the **personal** account: Billing → select the trial billing account → Manage permissions → add the admin user as **Billing Account Administrator**. This single grant lets org projects spend the trial credits. It lives on the billing account, outside the org node — which matters, because the org's domain-restriction guardrail (applied in step 7) will refuse any future org-level grants to the personal account.

## 5. Budget alert — before any resource exists

Billing → Budgets & alerts → create a budget on the whole account (this repo used $30) with thresholds and email alerts. Non-negotiable ordering: the alert exists before the first resource does.

## 6. Seed project, state bucket, bootstrap roles

As the admin user in Cloud Shell (fill in your IDs):

```bash
ORG=<numeric-org-id>
BILLING=<XXXXXX-XXXXXX-XXXXXX>

# Bootstrap roles. organizationAdmin is auto-granted to the Workspace
# super admin at org creation; these two are not:
for role in roles/orgpolicy.policyAdmin roles/resourcemanager.folderAdmin; do
  gcloud organizations add-iam-policy-binding $ORG \
    --member=user:admin@your-domain --role=$role
done

gcloud projects create paved-org-seed --organization=$ORG
gcloud billing projects link paved-org-seed --billing-account=$BILLING
gcloud services enable cloudresourcemanager.googleapis.com \
  orgpolicy.googleapis.com iam.googleapis.com serviceusage.googleapis.com \
  iamcredentials.googleapis.com sts.googleapis.com \
  --project=paved-org-seed
gcloud config set project paved-org-seed

BUCKET=paved-org-tfstate-$ORG   # bucket names are global; suffix disambiguates
gcloud storage buckets create gs://$BUCKET --project=paved-org-seed \
  --location=us-east1 --uniform-bucket-level-access
gcloud storage buckets update gs://$BUCKET --versioning
```

Cloud Shell may not ship Terraform. Install the static binary into your (persistent) home directory — no package manager needed:

```bash
mkdir -p ~/bin
curl -sLO https://releases.hashicorp.com/terraform/1.9.8/terraform_1.9.8_linux_amd64.zip
unzip -o terraform_1.9.8_linux_amd64.zip -d ~/bin && rm terraform_1.9.8_linux_amd64.zip
echo 'export PATH=$HOME/bin:$PATH' >> ~/.bashrc && export PATH=$HOME/bin:$PATH
```

## 7. The one sanctioned local apply

Clone this repo, then create the two local-only files (both gitignored — real identifiers never enter the public repo):

```bash
cd org

cat > backend.hcl <<EOF
bucket = "paved-org-tfstate-<numeric-org-id>"
prefix = "org"
EOF

cat > terraform.tfvars <<EOF
org_id                = "<numeric-org-id>"
directory_customer_id = "<C0...>"
seed_project_id       = "paved-org-seed"
github_repository     = "<YourGitHubUser>/paved-org"
state_bucket          = "paved-org-tfstate-<numeric-org-id>"
EOF

terraform init -backend-config=backend.hcl
terraform plan
terraform apply
```

> **Trap 5 — `409 Requested entity already exists`.** Google pre-enforces a secure-by-default bundle of org policies on newly created organizations, so the first apply collides with a few of them. This is expected. Import each conflicting policy, then re-plan:
>
> ```bash
> terraform import google_org_policy_policy.<name> \
>   organizations/<org-id>/policies/<constraint>
> ```
>
> The follow-up plan should show only in-place updates (where this repo is stricter than Google's default) and end, after apply, with `No changes. Your infrastructure matches the configuration.` Importing beats ignoring: an unmanaged default is drift you can't detect.

> **Trap 6 — the WIF trust condition is case-sensitive.** `github_repository` must match your repo's canonical capitalization exactly (`YourUser/paved-org`, not `youruser/paved-org`). GitHub's OIDC token carries the canonical form; a casing mismatch applies cleanly and then rejects every pipeline authentication with no obvious error pointing here.

## 8. Hand the wheel to the pipeline

Push the repo to GitHub, then set the repository **variables** the workflows read (Settings → Secrets and variables → Actions → Variables) — values come from `terraform output` and your notes: `GCP_WIF_PROVIDER`, `GCP_DEPLOYER_SA`, `TF_STATE_BUCKET`, `ORG_ID`, `DIRECTORY_CUSTOMER_ID`, `SEED_PROJECT_ID`.

From here, no local applies. Open a trivial PR (a comment change in `org/`) and watch plan-on-PR render "no changes"; merge and watch apply-on-merge converge. That PR is the pipeline's birth certificate — screenshot it for `docs/evidence/`.

## 9. What "done" looks like

`terraform plan` converged and empty; seven constraints live at the org root; two folders; a WIF pool trusting exactly one repository; a deployer service account with least-privilege org roles and zero keys — zero keys anywhere, which is the point.

## 10. Pipeline-era traps (7–9)

The traps above end when the pipeline takes over. These three begin there.

> **Trap 7 — the deployer must be able to read everything in its own state, and cannot grant itself anything.** The first pipeline plan 403s if the deployer's roles cover only what it *changes* (org policies, folders) but not what its state *contains* — refreshing org-level IAM bindings requires `getIamPolicy`. Fix here: `roles/iam.securityReviewer` at the org plus pool/SA admin scoped to the seed project, each grant commented in `org/wif.tf`. The deeper rule: the deployer deliberately cannot write org IAM, even for itself — that power would be pipeline self-escalation. When a change gives the pipeline a new resource class to manage, a human pre-grants the new roles, then the PR brings the bindings under Terraform management (`terraform import` for org-level ones). Also: IAM propagates in seconds-to-minutes — re-run before debugging.

> **Trap 8 — the scanner flags the pipeline's own identity plumbing.** checkov fails CKV_GCP_125 on the WIF provider (it cannot resolve the Terraform variable inside `attribute_condition`, so it assumes the trust policy is open) and CKV_GCP_49 on the deployer's project-level `serviceAccountAdmin` grant (a real escalation pattern, accepted deliberately: the seed project's only service account *is* the deployer). Both are skipped inline with `#checkov:skip=` comments carrying the rationale — acknowledged findings beat silenced scanners.

> **Trap 9 — logging is bootstrap-shaped, five different ways.** (1) Custom log buckets exist only under *projects* — org and folder levels have just the built-in `_Default`/`_Required` (the "organization bucket config" Terraform resource only tunes those; it creates nothing). (2) Org sinks write via a Google-managed service agent that is provisioned *lazily* — the first grant to it can race its existence; granting by hand or retrying wins the race. (3) `terraform import` validates nothing — it records whatever ID you assert, and a failed create followed by a trusting import leaves a phantom in state that only explodes on the next refresh. Verify a resource exists before importing it. (4) Log buckets soft-delete with a 7-day grace period — a destroy/recreate inside the window fails until `gcloud logging buckets undelete`, then re-import. (5) The provider records the bucket's parent as `projects/<id>`; a bare project ID in config reads as a replacement-forcing diff — which restarts problem (4). Read the plan before every apply; it is the only gate that catches all five.
