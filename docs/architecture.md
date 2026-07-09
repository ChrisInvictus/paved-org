# Architecture

## The three acts

```
Act 1: THE PAVEMENT (org layer)
  GCP Organization
  ├── Org policies (Terraform): the secure-by-default constraint set
  ├── Folder hierarchy: /workloads, /sandbox
  └── Project factory module: vends pre-hardened projects

Act 2: THE KEYLESS ROAD (deployment identity)
  GitHub Actions ──OIDC──> Workload Identity Federation pool
  └── plan-on-PR · apply-on-merge · state in a versioned GCS bucket

Act 3: THE WORKLOAD (zero trust in action)
  A vended project runs a Cloud Run demo app
  └── fronted by Identity-Aware Proxy: no VPN, no public ingress,
      every request identity-checked
```

## A taxonomy note

The platform-engineering literature distinguishes **paved roads** — recommended defaults, here the project factory — from **guardrails** — enforced boundaries, here the org policies — and **golden paths** — opinionated routes through a task, here the vending workflow itself. This repo implements one of each, which is why the layers feel different: the factory makes the right thing easy; the policies make the wrong thing impossible; the pipeline makes the whole thing repeatable.

## Design decisions

### Stateful state, stateless runners

Two things get called "state" in a Terraform pipeline, and this repo deliberately splits them. **Terraform state is stateful**: it lives in a GCS bucket with object versioning enabled, initialized via a partial backend config so the bucket name never appears in committed code. The GCS backend provides state locking natively, and both workflows share a single GitHub Actions concurrency lane (`terraform-state`) so a PR plan and a merge apply can never race. Versioning on the bucket doubles as a rollback and audit trail for every state transition the org has ever made.

**The runners are stateless**: ephemeral GitHub-hosted VMs that hold nothing between jobs. A runner that keeps nothing has nothing to leak — combined with Workload Identity Federation it possesses only a federated token that expires in minutes. Durable record in the bucket; disposable compute in the pipeline.

### Keyless by construction

The org enforces `iam.disableServiceAccountKeyCreation`, and the pipeline that enforces it authenticates without a key: GitHub's OIDC issuer signs a claim about the workflow run, and the WIF provider exchanges it for short-lived credentials. The trust condition pins the `repository` claim to exactly this repo (the claim is case-sensitive — see bootstrap.md). The deployer service account holds `orgpolicy.policyAdmin` and `resourcemanager.folderAdmin`, scoped to what the pipeline actually manages, and deliberately not `organizationAdmin`: a compromised pipeline could corrupt policies (visible, revertable via state history) but could not silently rewrite org IAM.

### Import over ignore

Newly created GCP organizations arrive with several org policies pre-enforced by Google. The bootstrap collided with three (`409 Requested entity already exists`); the resolution was `terraform import`, bringing Google's defaults under management rather than leaving them as unmanaged, undrift-detectable configuration. Where this repo's spec is tighter than the default (domain-restricted sharing pinned to a single directory customer ID), the import-then-apply sequence reconciles the difference in code.

### The bootstrap exception

Exactly one local `terraform apply` is sanctioned: the one that creates the guardrails and the WIF plumbing, because a pipeline cannot mint its own identity. Every apply after that goes through plan-on-PR / apply-on-merge. The exception is documented, timestamped by the first commit, and never repeated — dogfooding the paved road.

### One real cost, bounded in time

Control-plane configuration (policies, folders, IAM, WIF) is free. The only meaningfully priced component is the global external HTTPS load balancer that IAP requires (~$18/month), so the workload layer's lifecycle is: apply, capture evidence, destroy — roughly 48 hours of life, about $1.20. The `destroy`/`apply` round trip is the reproducibility demo.
