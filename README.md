# DevOpsPro

A complete reference project showing modern DevOps practices end to end. It includes a small
Python microservice and the full platform around it: containers, CI/CD, supply-chain security,
GitOps and progressive delivery, infrastructure as code on HCP Terraform, an AI coding agent
(Google Jules) wired into the workflow, and SLO-based observability.

**Runs on free tiers only:** one AWS Free Tier EC2 node (k3s) hosts dev, staging and prod;
HCP Terraform Free, GitHub Actions/GHCR on a public repo, and Jules cover the rest. See
[Cost](#cost-aws-free-plan).

## What's inside

| Area | Implementation |
|---|---|
| **App** | FastAPI service · 12-factor config · JSON logs with request IDs · `/healthz` `/readyz` `/metrics` · graceful shutdown |
| **Quality gates** | ruff (lint + format) · mypy strict · pytest with 85% coverage floor · pre-commit hooks |
| **Security (shift-left)** | CodeQL · Bandit · pip-audit · gitleaks · Trivy (IaC + image) · hadolint · Dependabot |
| **Container** | Multi-stage build · non-root UID 10001 · read-only rootfs · no capabilities · OCI labels · HEALTHCHECK |
| **Supply chain** | SBOM + SLSA provenance attestations · keyless cosign signing · signature verified before promotion · digest-pinned deploys |
| **CI/CD** | GitHub Actions: test → scan → build → smoke test → push → GitOps bump to dev; tag → verified, signed release |
| **Kubernetes** | Helm chart: probes (startup/liveness/readiness) · HPA · PDB · NetworkPolicy (default deny egress) · topology spread · seccomp · preStop drain · helm test · optional Argo Rollouts canary |
| **GitOps** | Argo CD (core) ApplicationSet for dev, staging and prod, auto-sync with prune and self-heal; app-of-apps bootstrapped on first boot |
| **Progressive delivery** | Tag → staging automatically → approval on the `prod` GitHub environment → Argo Rollouts canary with Prometheus analysis (5xx ratio, p95) → promote or automatic rollback |
| **AI agent** | Google Jules via its REST API: label an issue `jules`, or let a failed `main` build open a fix PR. Gated to maintainers, guided by `AGENTS.md` |
| **IaC** | Terraform: VPC with no NAT · one Free Tier EC2 node with k3s (IMDSv2, encrypted gp3, no SSH, SSM-only access, standard CPU credits) · AWS budget alarm · GitHub deployment environments. Free-tier-only instance types are enforced by validation |
| **HCP Terraform** | Managed as code (`tfe` provider): organization → one project per environment → one workspace per environment. VCS-driven, OIDC dynamic credentials with split plan/apply roles, optional drift detection and teams (paid HCP features, off by default) |
| **Observability** | Prometheus · multi-window SLO burn-rate alerts · Grafana golden-signals dashboard · runbook-linked alerts |

## Repository layout

```
app/                      Python service, tests, Dockerfile
deploy/helm/devopspro/    Helm chart (alert rules live in files/alerts.yml)
deploy/environments/      Per-env values (dev, staging, prod), pinned to image digests
deploy/argocd/            ApplicationSet + platform/ add-ons (Argo Rollouts, Prometheus)
infra/terraform/hcp/      HCP Terraform org, projects, workspaces, OIDC roles, GitHub bits
infra/terraform/          environments/{dev,staging,prod}, platform/cluster, modules/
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
   scan, Terraform validate/tflint, Helm render plus kubeconform, Trivy config scan, image
   build, Trivy image scan and container smoke test. HCP Terraform posts speculative plans for
   affected workspaces.
2. **Merge to `main`:** the image is pushed to GHCR with SBOM and provenance and signed with cosign,
   and its **digest** is committed to `deploy/environments/dev/values.yaml`, which Argo CD syncs to dev.
   HCP Terraform applies changed workspaces (prod waits for confirmation). If the build fails,
   Jules is handed the logs and opens a fix PR.
3. **Tag `vX.Y.Z`** on a main commit that passed CI: the signature is verified and the same image is
   published as `X.Y.Z`. Its digest is pinned in staging (Argo CD syncs). The `deploy-prod` job then
   waits for a maintainer to approve the `prod` environment, pins prod, and Argo Rollouts runs a
   canary judged by Prometheus on the SLO metrics: it promotes, or aborts and rolls back.
4. **Rollback:** revert the `deploy(<env>)` commit; Argo CD syncs the previous digest. A failed
   canary rolls itself back (see the runbook).

See [docs/architecture.md](docs/architecture.md) and [docs/runbook.md](docs/runbook.md).

## One-time setup

1. **AWS:** an account on the **Free plan** (opened on or after 2025-07-15). On that plan AWS
   cannot bill you; usage is paid from the sign-up credits.
2. **HCP Terraform:** follow [infra/terraform/hcp/README.md](infra/terraform/hcp/README.md). This
   creates the organization, the projects and workspaces, the OIDC roles, the GitHub token
   variable set, and the GitHub `jules` label and secret.
3. **Environments:** the `devopspro-dev`, `devopspro-staging` and `devopspro-prod` workspaces
   create the matching GitHub deployment environments (prod requires your approval).
4. **Cluster:** confirm the apply in `devopspro-cluster`. The node installs k3s and Argo CD and syncs
   everything else from git (about 5 minutes). Then, with the AWS CLI and Session Manager plugin:
   ```bash
   aws ssm start-session --target <instance_id>      # shell: sudo kubectl get applications -A
   aws ssm start-session --target <instance_id> --document-name AWS-StartPortForwardingSession \
     --parameters portNumber=80,localPortNumber=8080
   # browse http://dev.devopspro.localhost:8080, http://staging.devopspro.localhost:8080, http://devopspro.localhost:8080
   ```
   Nothing is reachable from the Internet unless you set `ingress_cidrs` on the workspace.
5. **First release:** tag `v1.0.0` on a green `main` commit. Until then staging and prod point at
   a `1.0.0` image that does not exist yet and show `ImagePullBackOff`.
6. **Jules:** install the Jules GitHub app on the repo at jules.google.com, create an API key, and set
   `TF_VAR_jules_api_key` when applying the hcp root (or add the `JULES_API_KEY` secret manually).
7. **GitHub:** branch protection on `main` (required checks, CODEOWNERS review). Allow
   `github-actions[bot]` to push for the digest pins, or switch those steps to open PRs.

## Cost (AWS Free plan)

| Item | Approx. per month (paid from credits) |
|---|---|
| EC2 `t3.small` (2 vCPU burst, 2 GB) with standard CPU credits | USD 15 |
| 20 GB gp3 root volume (encrypted with the AWS-managed key) | USD 1.60 |
| Public IPv4 address | USD 3.60 |
| VPC, Internet gateway, IAM, SSM Session Manager, one AWS budget | free |
| **Total** | **about USD 20**, so USD 100 of credits lasts ~5 months and USD 200 covers the plan's 6 months |

Not used, because they bill: EKS (USD 73/cluster/month), NAT gateways, load balancers, KMS customer
keys, detailed monitoring, T3 unlimited mode. The cluster workspace refuses non-Free-Tier instance
types. Stop the instance when you are not using it to save credits (`aws ec2 stop-instances`); the
public IP is released while stopped. A budget alarm (set `budget_alert_email`) emails you at 80%
of USD 25 actual and 100% forecast. Once the Free plan ends you must upgrade the account to keep
it, and from then on these amounts are billed: destroy the `devopspro-cluster` workspace first if
you do not want that.

## Hardening further

- Pin GitHub Actions to commit SHAs (Dependabot keeps them current)
- Enforce signed images at admission with Kyverno or Sigstore policy-controller
- Move prod to its own node/account (and EKS) once it carries real traffic
- Narrow the HCP apply roles from AdministratorAccess to per-workspace policies
- Replace the in-memory store with a managed database and External Secrets Operator
- Add OpenTelemetry tracing

## License

MIT
