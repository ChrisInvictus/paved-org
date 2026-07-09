# Act 3 runbook: the workload on the paved road

The demo layer costs real money (~$18/mo of load balancer, prorated). This
runbook keeps it alive for hours, not days: build → evidence → destroy.
Everything infrastructure goes through the pipeline; the only human steps are
the ones that *cannot* go through it (pre-grants, an image build, DNS, and
clicking around as two different identities to photograph IAP).

## 0. Pre-grants (human, once — trap 7 pattern, third appearance)

The deployer is about to vend projects and link billing. It cannot grant
itself either power:

```bash
DEPLOYER=serviceAccount:paved-org-deployer@paved-org-seed.iam.gserviceaccount.com
ORG=<numeric-org-id>
BILLING=<XXXXXX-XXXXXX-XXXXXX>
WORKLOADS_FOLDER=<folders/NNN — from: terraform output workloads_folder_id>

# vend rights, scoped to the workloads folder (not the org)
gcloud resource-manager folders add-iam-policy-binding ${WORKLOADS_FOLDER#folders/} \
  --member=$DEPLOYER --role=roles/resourcemanager.projectCreator

# billing rights, on the billing account (the org admin holds Billing Account Admin)
gcloud billing accounts add-iam-policy-binding $BILLING \
  --member=$DEPLOYER --role=roles/billing.user
gcloud billing accounts add-iam-policy-binding $BILLING \
  --member=$DEPLOYER --role=roles/billing.costsManager   # budget guard

# the budgets API call needs a quota project; enable it on the seed
gcloud services enable billingbudgets.googleapis.com --project=paved-org-seed
```

## 1. Repo variables and secrets (GitHub)

```bash
gh variable set BILLING_ACCOUNT --body "<XXXXXX-XXXXXX-XXXXXX>"
# SECRETS, not variables — workflow logs print env values, and logs go
# public with the repo. Domains and emails stay out of logs.
gh secret set DEMO_DOMAIN --body "demo.<your-domain>"
gh secret set IAP_MEMBERS --body '["user:admin@<your-domain>"]'
```

## 2. Phase-1 PR: factory + vended project (no workload yet)

Branch `feat/act3-factory`, containing: `modules/project-factory/`,
`workloads/demo/` (with `app_image` defaulting to empty — the phase gate),
and the matrixed `plan.yml`/`apply.yml`. Open the PR, **read both plan
comments** (org stack: no changes; demo stack: project + APIs + registry +
budget), merge on green, watch apply.

The vend happening through a PR *is* the paved-road demo — screenshot the
demo-stack plan comment.

## 3. Build the app image (human — a build, not an apply)

```bash
cd workloads/demo/app
AR=$(cd .. && terraform output -raw artifact_registry 2>/dev/null)  # or read from apply logs
gcloud builds submit --project <vended-project-id> \
  --tag $AR/iap-demo:v1 .
```

## 4. Phase-2 PR: set the image, deploy the workload

Branch `feat/act3-workload`; single-line change in `workloads/demo/variables.tf`
(`app_image` default → the `:v1` image path — an image path in a public repo is
fine; it contains a project ID, not a secret). PR → demo plan shows the Cloud
Run service, NEG, backend (IAP enabled), cert, proxy, forwarding rule, IAP
members → merge → apply.

Then DNS: `terraform output lb_ip` (or the apply log) → Cloudflare →
`demo` A record → that IP → **DNS only (gray cloud — Google's managed cert
must see the LB directly; proxying breaks issuance)**. Cert provisioning
takes 15–60 min after DNS resolves. `watch` it:

```bash
gcloud compute ssl-certificates describe iap-demo-cert \
  --project <vended-project-id> --format='value(managed.status)'
# PROVISIONING → ACTIVE
```

Known lazy-agent race (trap 9, lesson 2): if the apply fails granting
`run.invoker` to IAP's service agent before it exists, re-run the failed
job — creation of the backend with IAP forces the agent into being.

## 5. Evidence capture (rows 5–7)

Mint the unauthorized identity first: admin.google.com → Users → Add
`guest@<your-domain>` (Cloud Identity Free covers 50 users).

- **Row 5 (allow):** browser as admin@ → `https://demo.<your-domain>` →
  screenshot the Google sign-in interstitial (the IAP challenge), then the
  app page showing *IAP-asserted identity: admin@…* →
  `act3-iap-identity-challenge.png` + `act3-iap-asserted-identity.png`
- **Row 6 (deny):** incognito window as guest@ → same URL → screenshot the
  **403: access denied** page → `act3-iap-403-unauthorized.png`
- **Row 7 (reproducibility):** captured at teardown, below.

## 6. Teardown (within ~48h — the cost story depends on it)

The destroy also goes through the road: PR that flips `app_image` back to
`""` destroys the entire paid layer (LB, cert, Cloud Run) while keeping the
vended project — plan comment shows exactly the paid resources leaving;
screenshot it, that plus the earlier phase-2 plan is **row 7**, the
destroy/apply round trip in pipeline form. (Full teardown including the
project: `terraform destroy` of the demo stack is documented but optional —
an empty vended project costs $0 and demos the factory live.)

Flip evidence rows 5–7 ✅, update the README's 🔜 line, and Act 3 is done:
tag v1.0.0, final README pass, publication checklist.
