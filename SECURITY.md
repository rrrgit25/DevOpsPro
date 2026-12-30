# Security Policy

Report vulnerabilities privately via **GitHub Security Advisories** ("Report a vulnerability"
on the Security tab). Please do not open public issues for security problems.
We aim to acknowledge within 2 business days.

## Supply-chain controls in this repo
- Dependencies, base images and actions updated weekly by Dependabot
- SAST (CodeQL, Bandit), dependency audit (pip-audit), secret scanning (gitleaks)
- IaC misconfiguration and image CVE scanning (Trivy), builds fail on HIGH/CRITICAL
- Images signed keylessly with Sigstore cosign, with SBOM and SLSA provenance attestations
- Deployments reference immutable image digests
