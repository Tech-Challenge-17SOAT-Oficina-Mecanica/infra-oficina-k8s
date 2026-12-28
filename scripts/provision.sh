#!/usr/bin/env bash
# Uso pela pipeline: bash scripts/provision.sh plan|apply
#   plan   mostra as mudancas do cluster, sem criar nem alterar recursos (branch homolog)
#   apply  prepara o bucket de estados, o cluster e os namespaces (branch main)
set -euo pipefail
mode=${1:-}
[[ "$mode" == plan || "$mode" == apply ]] || { echo 'Uso: provision.sh plan|apply' >&2; exit 1; }

source scripts/discover-aws-infra.sh
source scripts/terraform-safe-apply.sh

init_module() { # diretorio chave
  terraform -chdir="$1" init -input=false -reconfigure \
    -backend-config="bucket=$STATE_BUCKET" -backend-config="key=$2" \
    -backend-config='region=us-east-1' -backend-config='encrypt=true' \
    -backend-config='use_lockfile=true' \
    -backend-config="allowed_account_ids=[\"$EXPECTED_ACCOUNT_ID\"]"
}

if [[ "$mode" == apply ]]; then
  bash scripts/prepare-aws-state.sh
elif ! bucket_status=$(aws s3api head-bucket --bucket "$STATE_BUCKET" --expected-bucket-owner "$EXPECTED_ACCOUNT_ID" 2>&1); then
  # 403 tambem pode ser falta de permissao: nunca tratar como bucket inexistente.
  if [[ "$bucket_status" != *'(404)'* && "$bucket_status" != *'NoSuchBucket'* ]]; then
    echo "$bucket_status" >&2
    exit 1
  fi
  echo 'Conta ainda sem bucket de estados: plano calculado como primeira criacao.'
  printf 'terraform {\n  backend "local" {}\n}\n' > terraform/cluster/backend_override.tf
  trap 'rm -f terraform/cluster/backend_override.tf' EXIT
  terraform -chdir=terraform/cluster init -input=false -reconfigure
  safe_plan terraform/cluster
  exit 0
fi

# Chaves proprias deste repositorio: o estado antigo, que inclui o banco, nao e reutilizado.
init_module terraform/cluster infra-k8s/cluster/terraform.tfstate
state=$(state_addresses terraform/cluster)
if [[ -n "$state" ]]; then verify_state_account terraform/cluster "$EXPECTED_ACCOUNT_ID"; fi
clusters=$(aws eks list-clusters --output json)
if ! grep -Fxq 'aws_eks_cluster.oficina' <<< "$state" &&
  jq -e --arg name "$TF_VAR_cluster_name" '.clusters | index($name) != null' <<< "$clusters" > /dev/null; then
  echo 'Ja existe um cluster com esse nome fora do estado deste repositorio. Remova o antigo ou importe-o antes de continuar.' >&2
  exit 1
fi

if [[ "$mode" == plan ]]; then
  safe_plan terraform/cluster
  echo 'Somente plano: nada foi criado ou alterado. Os namespaces sao aplicados na main.'
  exit 0
fi

repositories=$(aws ecr describe-repositories --output json)
if ! grep -Fxq 'aws_ecr_repository.api' <<< "$state" &&
  jq -e --arg name "$TF_VAR_ecr_repository" 'any(.repositories[]; .repositoryName == $name)' <<< "$repositories" > /dev/null; then
  terraform -chdir=terraform/cluster import -input=false aws_ecr_repository.api "$TF_VAR_ecr_repository"
fi
safe_apply terraform/cluster

init_module terraform/namespaces infra-k8s/namespaces/terraform.tfstate
export CLUSTER_NAME="$TF_VAR_cluster_name"
export KUBECONFIG="${RUNNER_TEMP:?Runner temporario necessario}/oficina-kubeconfig"
export TF_VAR_kubeconfig_path="$KUBECONFIG"
aws eks update-kubeconfig --name "$CLUSTER_NAME" --region us-east-1 --alias oficina-aws --kubeconfig "$KUBECONFIG"
bash scripts/with-eks-access.sh bash scripts/apply-namespaces.sh
echo 'Cluster e namespaces prontos. Proximo passo: repositorio infra-oficina-db.'
