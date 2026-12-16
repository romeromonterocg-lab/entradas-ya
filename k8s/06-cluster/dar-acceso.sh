#!/usr/bin/env bash
# Da acceso a un usuario o rol IAM, limitado al namespace entradasya.
# Uso: ./dar-acceso.sh arn:aws:iam::<cuenta>:user/<nombre>
set -euo pipefail
ARN="${1:?Falta el ARN del usuario o rol}"
CLUSTER="${CLUSTER:-entradasya}"; REGION="${REGION:-us-east-1}"
aws eks create-access-entry --cluster-name "$CLUSTER" --region "$REGION" --principal-arn "$ARN"
aws eks associate-access-policy --cluster-name "$CLUSTER" --region "$REGION" --principal-arn "$ARN" \
  --policy-arn arn:aws:eks::aws:cluster-access-policy/AmazonEKSEditPolicy \
  --access-scope type=namespace,namespaces=entradasya
