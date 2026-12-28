#!/usr/bin/env bash
# Chamado por provision.sh depois de liberar o acesso temporario do runner ao EKS.
set -euo pipefail
source scripts/terraform-safe-apply.sh
if ! kubectl --context oficina-aws auth can-i create namespaces --quiet; then
  echo 'A identidade AWS nao tem permissao para criar namespaces no EKS. Terraform nao sera aplicado.' >&2
  exit 1
fi
state=$(state_addresses terraform/namespaces)
for ambiente in homologacao producao; do
  if ! grep -Fxq "kubernetes_namespace_v1.ambiente[\"$ambiente\"]" <<< "$state"; then
    # Uma falha de autenticacao nao pode ser interpretada como namespace ausente.
    namespace=$(kubectl --context oficina-aws get namespace "oficina-$ambiente" --ignore-not-found -o name)
    if [[ -n "$namespace" ]]; then
      echo "Namespace oficina-$ambiente existe fora do estado. Importe-o antes de continuar." >&2
      exit 1
    fi
  fi
done
safe_apply terraform/namespaces
