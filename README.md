# DevOpsPro

A complete reference project showing modern DevOps practices end to end. It includes a small
Python microservice and the full platform around it: containers, CI/CD, supply-chain security,
GitOps delivery, infrastructure as code and SLO-based observability.

## What's inside

| Area | Implementation |
|---|---|
| **App** | FastAPI service · 12-factor config · JSON logs with request IDs · `/healthz` `/readyz` `/metrics` · graceful shutdown |
| **Quality gates** | ruff (lint + format) · mypy strict · pytest with 85% coverage floor · pre-commit hooks |
| **Security (shift-left)** | CodeQL · Bandit · pip-audit · gitleaks · Trivy (IaC + image) · hadolint · Dependabot |
| **Container** | Multi-stage build · non-root UID 10001 · read-only rootfs · no capabilities · OCI labels · HEALTHCHECK |
| **Supply chain** | SBOM + SLSA provenance attestations · keyless cosign signing · signature verified before promotion · digest-pinned deploys |
| **CI/CD** | GitHub Actions: test → scan → build → smoke test → push → GitOps bump to dev; tag → promote PRs to staging/prod |
| **Kubernetes** | Helm chart: probes (startup/liveness/readiness) · HPA · PDB · NetworkPolicy (default deny egress) · topology spread · seccomp · preStop drain · helm test |
| **GitOps** | Argo CD ApplicationSet: one app per `deploy/environments/*`, auto-sync with prune and self-heal |
| **IaC** | Terraform: VPC (flow logs, per-AZ NAT in prod) · EKS (managed nodes, audit logs, Pod Identity) · GitHub OIDC role · S3 state with native locking |
| **Observability** | Prometheus · multi-window SLO burn-rate alerts · Grafana golden-signals dashboard · runbook-linked alerts |

## Repository layout

```
app/                      Python service, tests, Dockerfile
deploy/helm/devopspro/    Helm chart (alert rules live in files/alerts.yml)
deploy/environments/      Per-env values: dev, staging, prod  (the GitOps "desired state")
deploy/argocd/            AppProject + ApplicationSet
infra/terraform/          bootstrap/ (state bucket), modules/, environments/{dev,prod}
monitoring/               Prometheus + Grafana config for the local stack
.github/                  Workflows, Dependabot, CODEOWNERS, templates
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

1. **Pull request:** lint, types, tests, SAST, dependency audit, secret scan, Terraform
   validate/tflint, Helm lint plus kubeconform, Trivy config scan, image build, Trivy image scan and
   container smoke test. Terraform changes get a `plan` comment.
2. **Merge to `main`:** the image is pushed to GHCR with SBOM and provenance, signed with cosign,
   and its **digest** is committed to `deploy/environments/dev/values.yaml`. Argo CD syncs dev.
3. **Tag `vX.Y.Z`** on a commit that passed main CI: the signature is verified, the same image is
   retagged (build once, promote many), and PRs open to bump staging and prod. Prod needs a
   CODEOWNERS review.
4. **Rollback:** `git revert` the promotion commit. Argo CD converges to the previous digest.

See [docs/architecture.md](docs/architecture.md) and [docs/runbook.md](docs/runbook.md).

## One-time setup

1. **State bucket:** `terraform -chdir=infra/terraform/bootstrap apply -var state_bucket_name=<unique-name>`
2. **Infra:** `cd infra/terraform/environments/dev && terraform init -backend-config=backend.hcl && terraform apply`
   (copy the `*.example` files first). Apply dev before prod: dev creates the account's GitHub OIDC provider.
   The EKS API is **private by default**. Use a VPN, bastion or SSM for `kubectl`, or set
   `endpoint_public_access = true` with specific `endpoint_public_access_cidrs`.
3. **GitHub settings:**
   - Repository variables: `AWS_REGION`, `TF_STATE_BUCKET`, `AWS_TERRAFORM_ROLE_ARN`
   - Environments: `dev`, `staging`, `prod` (required reviewers), `dev-plan`, `prod-plan`
   - Branch protection on `main`: required checks, CODEOWNERS review, signed commits.
     Allow `github-actions[bot]` to push to main for the dev bump, or switch that step to open a PR.
4. **Argo CD:** `kubectl apply -f deploy/argocd/` in a cluster running Argo CD.
   The staging/prod values enable `ServiceMonitor`/`PrometheusRule`, which require kube-prometheus-stack.

## Hardening further

- Pin GitHub Actions to commit SHAs (Dependabot keeps them current)
- Enforce signed images at admission with Kyverno or Sigstore policy-controller
- Add progressive delivery (Argo Rollouts canary gated on the SLO metrics)
- Replace the in-memory store with a managed database and External Secrets Operator
- Add OpenTelemetry tracing

## License

MIT
