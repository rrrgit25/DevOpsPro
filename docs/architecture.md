# Architecture

```
 Developer ──PR──▶ GitHub ──▶ CI (lint · test · SAST · IaC scan · secret scan)
                     │                 │
                     │                 ▼ merge to main
                     │        build ─▶ Trivy ─▶ smoke test ─▶ push GHCR
                     │                 (SBOM + SLSA provenance + cosign signature)
                     │                 │
                     │                 ▼
                     │        commit digest ─▶ deploy/environments/dev
                     │
                     ├── tag vX.Y.Z ─▶ verify signature ─▶ retag ─▶ PRs to staging / prod
                     │
                     └── infra/terraform/** ─▶ plan (PR comment) ─▶ apply (protected env, OIDC)

 Argo CD (in each cluster) ◀── watches main ── ApplicationSet: one app per environment
        │
        ▼
 EKS: Deployment (non-root, read-only FS, probes, PDB, HPA, NetworkPolicy, topology spread)
        │
        ▼
 Prometheus Operator (ServiceMonitor + PrometheusRule SLO alerts) ─▶ Grafana / Alertmanager
```

## Key decisions
| Decision | Rationale |
|---|---|
| **GitOps (Argo CD), pull-based** | CI holds no cluster credentials; git history is the audit log; drift is self-healed. |
| **Build once, promote by digest** | The bytes tested in dev are the bytes running in prod. |
| **Keyless signing (Sigstore)** | No signing keys to rotate or leak; identity is the GitHub workflow. |
| **OIDC to AWS** | No long-lived cloud credentials stored in GitHub. |
| **Helm + per-env values** | One chart, small reviewable env diffs. |
| **S3 backend with native lockfile** | Terraform >= 1.10 locks without a DynamoDB table. |
| **SLO burn-rate alerts** | Pages on user impact, not on noisy symptoms. |
