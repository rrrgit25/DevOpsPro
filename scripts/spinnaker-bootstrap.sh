#!/usr/bin/env bash
# One-time Spinnaker wiring after the staging/prod/spinnaker workspaces have applied.
# Needs: aws CLI + kubectl, network access to the private EKS endpoints (VPN/SSM), and
# admin kubeconfig contexts for both clusters.
#
#   ./scripts/spinnaker-bootstrap.sh <staging-kube-context> <prod-kube-context> [region]
#
# Creates the app namespaces (Spinnaker's access is namespace-scoped, so it cannot create
# them) and the spinnaker-kubeconfigs secret Clouddriver uses. The kubeconfigs hold no
# credentials: they call `aws eks get-token` with the Pod Identity role.
set -euo pipefail

STAGING_CTX="${1:?staging kube context}"
PROD_CTX="${2:?prod kube context}"
REGION="${3:-us-east-1}"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

kubeconfig() { # <env> <cluster>
  local endpoint ca
  endpoint=$(aws eks describe-cluster --region "$REGION" --name "$2" --query cluster.endpoint --output text)
  ca=$(aws eks describe-cluster --region "$REGION" --name "$2" --query cluster.certificateAuthority.data --output text)
  cat > "$TMP/$1" <<KUBECONFIG
apiVersion: v1
kind: Config
clusters:
  - name: $2
    cluster: {server: "$endpoint", certificate-authority-data: "$ca"}
users:
  - name: spinnaker
    user:
      exec:
        apiVersion: client.authentication.k8s.io/v1beta1
        command: aws
        args: [eks, get-token, --region, "$REGION", --cluster-name, "$2", --output, json]
contexts:
  - name: $1
    context: {cluster: $2, user: spinnaker}
current-context: $1
KUBECONFIG
}

ensure_ns() { kubectl --context "$1" create namespace "$2" --dry-run=client -o yaml | kubectl --context "$1" apply -f -; }

kubeconfig staging devopspro-staging
kubeconfig prod devopspro-prod

ensure_ns "$STAGING_CTX" devopspro-staging
ensure_ns "$PROD_CTX" devopspro-prod
ensure_ns "$PROD_CTX" spinnaker

kubectl --context "$PROD_CTX" -n spinnaker create secret generic spinnaker-kubeconfigs \
  --from-file=staging="$TMP/staging" --from-file=prod="$TMP/prod" \
  --dry-run=client -o yaml | kubectl --context "$PROD_CTX" apply -f -

ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
echo
echo "Done. Set the Spinnaker bucket in deploy/platform/spinnaker/spinnakerservice.yaml:"
echo "  sed -i 's/AWS_ACCOUNT_ID/${ACCOUNT}/g' deploy/platform/spinnaker/spinnakerservice.yaml"
echo "Then commit it, and apply deploy/argocd/platform/ to the prod cluster's Argo CD."
