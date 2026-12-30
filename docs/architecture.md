# Architecture

```
 Developer / Jules ──PR──▶ GitHub ──▶ CI (lint · test · SAST · IaC/manifest scan · secrets · image scan)
        ▲                     │                │
        │ issue labelled       │                ▼ merge to main
        │ `jules` or failed    │       build ─▶ Trivy ─▶ smoke ─▶ push GHCR (SBOM · provenance · cosign)
        └──── main build ◀─────┤                │
                               │                ▼
                               │       commit digest ─▶ deploy/environments/dev ─▶ Argo CD (dev cluster)
                               │
                               ├── tag vX.Y.Z ─▶ verify signature ─▶ retag X.Y.Z
                               │                       │
                               │                       ▼  Spinnaker (prod cluster, ns spinnaker)
                               │     deploy-staging: bake Helm ─▶ deploy staging ─▶ smoke Job
                               │                       ▼
                               │     deploy-prod:    manual judgment ─▶ canary (1 pod, track=canary)
                               │                     ─▶ Kayenta vs stable (5xx ratio, p95) ─▶ remove canary
                               │                     ─▶ rollout ─▶ auto-rollback on failure
                               │
                               └── infra/terraform/** ─▶ HCP Terraform (VCS-driven workspaces)

 HCP Terraform organization
 ├── devopspro-dev       / devopspro-dev        ─▶ VPC + EKS (dev)
 ├── devopspro-staging   / devopspro-staging    ─▶ VPC + EKS (staging) ──┐ remote state
 ├── devopspro-prod      / devopspro-prod       ─▶ VPC + EKS (prod)    ──┤ (tfe_outputs)
 └── devopspro-platform  / devopspro-spinnaker  ─▶ S3+KMS, IAM (Pod Identity), EKS access ◀┘
                         / devopspro-hcp        ─▶ this org itself, OIDC roles, GitHub label/secret
```

## Key decisions
| Decision | Rationale |
|---|---|
| **HCP Terraform: one project + workspace per environment** | Per-env access control (teams on projects), separate credentials, independent applies. Prod needs confirmation, and staging/prod get drift detection. |
| **OIDC dynamic credentials, split plan/apply roles** | No stored cloud keys. Plans run read-only. Trust is scoped to project + run phase. |
| **Argo CD for dev, Spinnaker for staging/prod** | Dev wants fast, hands-off GitOps sync. Production wants an approval gate, canary analysis and automated rollback, which is Spinnaker's strength. |
| **Pipelines-as-code via an in-cluster sync Job** | Pipelines live in git and are reviewed like code. Gate is never exposed. The Spinnaker Terraform providers are unmaintained and can't reach a private Gate from HCP runners. |
| **Canary shares the stable Service** | The canary pods take real traffic. The `track` label (via ServiceMonitor `podTargetLabels`) lets Kayenta compare canary vs stable on the SLO metrics. |
| **Namespace-scoped EKS access for Spinnaker** | Spinnaker can edit only `devopspro-staging` / `devopspro-prod`, never cluster-admin. |
| **Build once, promote by tag of a signed image** | The bytes tested in dev and staging are the bytes in prod, and the signature is verified before release. |
| **Jules behind maintainer gate + AGENTS.md guardrails** | Only write-access users can dispatch it. Its PRs face the same CI, CODEOWNERS and release flow as humans'. |
| **SLO burn-rate alerts** | Pages on user impact, not on noisy symptoms. |
