# DevOpsPro

A complete reference project showing modern DevOps practices end to end. It includes a small
Python microservice and the full platform around it: containers, CI/CD, supply-chain security,
GitOps and progressive delivery, infrastructure as code on HCP Terraform, an AI coding agent
(Google Jules) wired into the workflow, and SLO-based observability.

## What's inside

| Area | Implementation |
|---|---|
| **App** | FastAPI service · 12-factor config · JSON logs with request IDs · `/healthz` `/readyz` `/metrics` · graceful shutdown |
| **Quality gates** | ruff (lint + format) · mypy strict · pytest with 85% coverage floor · pre-commit hooks |
| **Security (shift-left)** | CodeQL · Bandit · pip-audit · gitleaks · Trivy (IaC + image) · hadolint · Dependabot |
| **Container** | Multi-stage build · non-root UID 10001 · read-only rootfs · no capabilities · OCI labels · HEALTHCHECK |
| **Supply chain** | SBOM + SLSA provenance attestations · keyless cosign signing · signature verified before promotion · digest-pinned deploys |
| **CI/CD** | GitHub Actions: test → scan → build → smoke test → push → GitOps bump to dev; tag → verified, signed release |
| **Kubernetes** | Helm chart: probes (startup/liveness/readiness) · HPA · PDB · NetworkPolicy (default deny egress) · topology spread · seccomp · preStop drain · helm test · canary mode |
| **GitOps (dev)** | Argo CD ApplicationSet, auto-sync with prune and self-heal; also installs the platform tooling |
| **Progressive delivery (staging/prod)** | Spinnaker via the Spinnaker Operator: Helm bake → staging → smoke Job → manual judgment → canary → Kayenta analysis → rollout → automatic rollback. Pipelines-as-code |
| **AI agent** | Google Jules via its REST API: label an issue `jules`, or let a failed `main` build open a fix PR. Gated to maintainers, guided by `AGENTS.md` |
| **IaC** | Terraform: VPC (flow logs, per-AZ NAT in prod) · private EKS (managed nodes, audit logs, Pod Identity) · Spinnaker S3/KMS/IAM |
| **HCP Terraform** | Managed as code (`tfe` provider): organization → one project per environment → one workspace per environment. VCS-driven, OIDC dynamic credentials with split plan/apply roles, drift detection, run triggers, optional teams |
| **Observability** | Prometheus · multi-window SLO burn-rate alerts · Grafana golden-signals dashboard · runbook-linked alerts |

## Repository layout

```
app/                      Python service, tests, Dockerfile
deploy/helm/devopspro/    Helm chart (alert rules live in files/alerts.yml)
deploy/environments/      Per-env values: dev (Argo CD), staging + prod (Spinnaker)
deploy/argocd/            Dev ApplicationSet; platform/ apps for the prod cluster
deploy/platform/          Spinnaker Operator, SpinnakerService, pipelines-as-code
infra/terraform/hcp/      HCP Terraform org, projects, workspaces, OIDC roles, GitHub bits
infra/terraform/          environments/{dev,staging,prod}, platform/spinnaker, modules/
monitoring/               Prometheus + Grafana config for the local stack
.github/                  Workflows (CI/CD, Release, CodeQL, Jules), Dependabot, CODEOWNERS
AGENTS.md                 Conventions and guardrails for coding agents (Jules)
docs/                     Architecture and runbook
```

## Quick start

```bash
make install        # venv + dev deps + pre-commit hooks
make test           # unit tests + coverage
make up             # app :8000/docs, Prometheus :9090, Grafana :3000 (admin/admin)
make kind-up        # deploy the Helm chart to a local kind cluster, then run helm test
make ci             # run lint, tests, helm lint and terraform validate locally
make help           # list all targets
```

## Delivery flow

1. **Pull request** (from a human or Jules): lint, types, tests, SAST, dependency audit, secret
   scan, Terraform validate/tflint, Helm and Kustomize render plus kubeconform, Trivy config scan, image
   build, Trivy image scan and container smoke test. HCP Terraform posts speculative plans for
   affected workspaces.
2. **Merge to `main`:** the image is pushed to GHCR with SBOM and provenance and signed with cosign,
   and its **digest** is committed to `deploy/environments/dev/values.yaml`, which Argo CD syncs to dev.
   HCP Terraform applies changed workspaces (prod waits for confirmation). If the build fails,
   Jules is handed the logs and opens a fix PR.
3. **Tag `vX.Y.Z`** on a main commit that passed CI: the signature is verified and the same image is
   published as `X.Y.Z`. Spinnaker's `deploy-staging` deploys and smoke-tests it, then
   `deploy-prod` waits for approval, runs a canary judged by Kayenta against stable on the SLO
   metrics, and rolls out or rolls back.
4. **Rollback:** dev reverts the bump commit. For prod, re-run `deploy-prod` with the previous version,
   or let the automatic undo-rollout handle a failed rollout (see the runbook).

See [docs/architecture.md](docs/architecture.md) and [docs/runbook.md](docs/runbook.md).

## One-time setup

1. **HCP Terraform:** follow [infra/terraform/hcp/README.md](infra/terraform/hcp/README.md). This
   creates the organization, the projects and workspaces, the OIDC roles, and the GitHub `jules`
   label and secret.
2. **Infrastructure:** merge or queue runs in order: `devopspro-dev`, `devopspro-staging`,
   `devopspro-prod`, then `devopspro-spinnaker`. The EKS APIs are **private**, so use a VPN, bastion or SSM for
   `kubectl` (or set `endpoint_public_access = true` with specific CIDRs).
3. **Dev cluster:** install Argo CD, then `kubectl apply -f deploy/argocd/project.yaml -f deploy/argocd/applicationset.yaml`.
4. **Spinnaker (prod cluster):** install Argo CD, run
   `./scripts/spinnaker-bootstrap.sh <staging-ctx> <prod-ctx>`, set the bucket name it prints in
   `deploy/platform/spinnaker/spinnakerservice.yaml`, commit, then `kubectl apply -f deploy/argocd/platform/`.
   UI: `kubectl -n spinnaker port-forward svc/spin-deck 9000`. For the very first prod release, run
   `deploy-prod` with `skipCanary=true`, since there is no stable baseline yet.
5. **Jules:** install the Jules GitHub app on the repo at jules.google.com, create an API key, and set
   `TF_VAR_jules_api_key` when applying the hcp root (or add the `JULES_API_KEY` secret manually).
6. **GitHub:** branch protection on `main` (required checks, CODEOWNERS review). Allow
   `github-actions[bot]` to push for the dev bump, or switch that step to open a PR.

## Hardening further

- Pin GitHub Actions to commit SHAs (Dependabot keeps them current)
- Enforce signed images at admission with Kyverno or Sigstore policy-controller
- Run Spinnaker on a dedicated management cluster and in a separate AWS account per environment
- Narrow the HCP apply roles from AdministratorAccess to per-workspace policies
- Replace the in-memory store with a managed database and External Secrets Operator
- Add OpenTelemetry tracing

## License

MIT
