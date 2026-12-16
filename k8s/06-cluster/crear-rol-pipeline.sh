#!/usr/bin/env bash
# Rol que GitHub Actions asume por OIDC (sin llaves guardadas).
# Solo lo acepta este repo en la rama indicada.
set -euo pipefail
REPO="romeromonterocg-lab/entradas-ya"
RAMA="${RAMA:-practica-docker-optimizada}"
CLUSTER="${CLUSTER:-entradasya}"; REGION="${REGION:-us-east-1}"
ROL="entradasya-pipeline"
CUENTA="$(aws sts get-caller-identity --query Account --output text)"
PROVEEDOR="arn:aws:iam::${CUENTA}:oidc-provider/token.actions.githubusercontent.com"

aws iam get-open-id-connect-provider --open-id-connect-provider-arn "$PROVEEDOR" >/dev/null 2>&1 ||
  aws iam create-open-id-connect-provider --url https://token.actions.githubusercontent.com \
    --client-id-list sts.amazonaws.com

aws iam create-role --role-name "$ROL" --assume-role-policy-document "{
  \"Version\": \"2012-10-17\",
  \"Statement\": [{
    \"Effect\": \"Allow\",
    \"Principal\": {\"Federated\": \"$PROVEEDOR\"},
    \"Action\": \"sts:AssumeRoleWithWebIdentity\",
    \"Condition\": {\"StringEquals\": {
      \"token.actions.githubusercontent.com:aud\": \"sts.amazonaws.com\",
      \"token.actions.githubusercontent.com:sub\": \"repo:${REPO}:ref:refs/heads/${RAMA}\"
    }}
  }]
}" >/dev/null

aws iam put-role-policy --role-name "$ROL" --policy-name describir-cluster --policy-document "{
  \"Version\": \"2012-10-17\",
  \"Statement\": [{\"Effect\": \"Allow\", \"Action\": \"eks:DescribeCluster\",
    \"Resource\": \"arn:aws:eks:${REGION}:${CUENTA}:cluster/${CLUSTER}\"}]
}"

bash "$(dirname "$0")/dar-acceso.sh" "arn:aws:iam::${CUENTA}:role/${ROL}"
echo "En GitHub > Settings > Variables crear AWS_ROLE_ARN = arn:aws:iam::${CUENTA}:role/${ROL}"
