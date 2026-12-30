# Architecture

```
 Developer / Jules ──PR──▶ GitHub ──▶ CI (lint · test · SAST · IaC/manifest scan · secrets · image scan)
        ▲                     │                │
        │ issue labelled       │                ▼ merge to main
        │ `jules` or failed    │       build ─▶ Trivy ─▶ smoke ─▶ push GHCR (SBOM · provenance · cosign)
        └──── main build ◀─────┤                │
                               │                ▼
                               │       pin digest ─▶ deploy/environments/dev
                               │
                               ├── tag vX.Y.Z ─▶ verify signature ─▶ retag X.Y.Z
                               │        ─▶ pin digest ─▶ deploy/environments/staging
                               │        ─▶ approval (GitHub environment "prod")
                               │        ─▶ pin digest ─▶ deploy/environments/prod
                               │
                               └── infra/terraform/** ─▶ HCP Terraform (VCS-driven workspaces)

 AWS Free Tier: one EC2 t3.small (public subnet, no NAT, no inbound by default, SSM access)
 └── k3s
     ├── argocd          Argo CD core: root app ─▶ ApplicationSet + platform add-ons (pull from Git)
     ├── argo-rollouts   canary controller
     ├── monitoring      Prometheus (scrapes annotated pods, keeps pod labels)
     ├── devopspro-dev       Deployment, 1 replica
     ├── devopspro-staging   Deployment, 1 replica
     └── devopspro-prod      Rollout, 2 replicas: canary 50% ─▶ AnalysisTemplate (5xx ratio, p95)
                             ─▶ promote, or abort + roll back to stable

 HCP Terraform organization
 ├── project devopspro-dev       / workspace devopspro-dev      ─▶ GitHub environment "dev" (main only)
 ├── project devopspro-staging   / workspace devopspro-staging  ─▶ GitHub environment "staging" (v* tags)
 ├── project devopspro-prod      / workspace devopspro-prod     ─▶ GitHub environment "prod" (v* tags, approval)
 └── project devopspro-platform  / workspace devopspro-cluster   ─▶ VPC, EC2 + k3s, IAM (SSM), budget alarm
                                 / workspace devopspro-hcp       ─▶ this org itself, OIDC roles, GitHub label/secret
```

## Key decisions
| Decision | Rationale |
|---|---|
| **Free tiers only** | One Free Tier EC2 node replaces three EKS clusters (EKS alone is USD 73/cluster/month). No NAT, load balancer or KMS customer key. Validation blocks non-Free-Tier instance types; a budget alarm watches credit burn. |
| **Environments as namespaces on one node** | The cheapest way to keep three real environments. The trade-off is shared blast radius and capacity; NetworkPolicies (enforced by k3s) and per-env resource limits contain it. |
| **HCP Terraform: one project + workspace per environment** | Per-env access control (teams on projects), separate credentials and independent applies. Prod and the cluster need confirmation. Drift detection is wired up but off, since it needs a paid HCP plan. |
| **Environment workspaces own GitHub deployment environments** | Who may deploy (branch/tag policy) and who must approve (prod) is code, reviewed and drift-checked like infrastructure. They need no AWS access. |
| **OIDC dynamic credentials, split plan/apply roles** | No stored cloud keys. Plans run read-only. Only the platform project can reach AWS. |
| **Argo CD core, pull-based** | Nothing pushes into the cluster and the Kubernetes API is never exposed. Core mode skips the API server/UI to fit in 2 GB. |
| **Argo Rollouts instead of Spinnaker** | Spinnaker needs 12 GB+ of memory. Argo Rollouts gives canary, metric analysis and automatic rollback in ~100 MB; the approval gate moved to the GitHub `prod` environment. |
| **Build once, promote by digest of a signed image** | The bytes tested in dev and staging are the bytes in prod, and the signature is verified before release. |
| **Jules behind maintainer gate + AGENTS.md guardrails** | Only write-access users can dispatch it. Its PRs face the same CI, CODEOWNERS and release flow as humans'. |
| **SLO burn-rate alerts** | Pages on user impact, not on noisy symptoms. |
