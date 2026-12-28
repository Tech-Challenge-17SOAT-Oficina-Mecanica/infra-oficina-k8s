#!/usr/bin/env bash
# Testes sem AWS: comandos simulados, com jq real para as regras de protecao.
set -euo pipefail
test_dir=$(cd "$(mktemp -d)" && pwd -P)
trap 'rm -rf "$test_dir"' EXIT
mkdir "$test_dir/bin"
export LOG="$test_dir/calls" CONFIG="$test_dir/config.json" PLAN="$test_dir/plan.json" RUNNER_TEMP="$test_dir"
export FAKE_ACCOUNT=123456789012 EXPECTED_ACCOUNT_ID=123456789012 ADMIN_CIDR='' CLUSTER_NAME=oficina-academy
export BUCKET=exists CLUSTERS='[]' STATE='' NAMESPACE='' KUBE_AUTH=0
unset AWS_VPC_ID AWS_EKS_CLUSTER_ROLE AWS_EKS_NODE_ROLE GITHUB_OUTPUT
cat > "$test_dir/bin/aws" <<'EOF'
#!/usr/bin/env bash
echo "aws $*" >> "$LOG"
case "$1 $2" in
  'sts get-caller-identity') echo "$FAKE_ACCOUNT" ;;
  's3api head-bucket')
    if [[ "$BUCKET" == missing ]]; then echo 'An error occurred (404)' >&2; exit 1; fi
    if [[ "$BUCKET" == denied ]]; then echo 'An error occurred (403)' >&2; exit 1; fi ;;
  'ec2 describe-vpcs') echo vpc-test ;;
  'iam list-roles') echo '{"Roles":[{"RoleName":"a-LabEksClusterRole-x"},{"RoleName":"a-LabEksNodeRole-x"}]}' ;;
  'ec2 describe-subnets') echo '{"Subnets":[{"SubnetId":"subnet-a","State":"available","MapPublicIpOnLaunch":true,"AvailableIpAddressCount":100,"AvailabilityZone":"a"},{"SubnetId":"subnet-b","State":"available","MapPublicIpOnLaunch":true,"AvailableIpAddressCount":100,"AvailabilityZone":"b"}]}' ;;
  'ec2 describe-route-tables') echo '{"RouteTables":[{"Associations":[{"Main":true}],"Routes":[{"State":"active","DestinationCidrBlock":"0.0.0.0/0","GatewayId":"igw-test"}]}]}' ;;
  'eks list-clusters') echo "{\"clusters\":$CLUSTERS}" ;;
  'eks describe-cluster') cat "$CONFIG" ;;
  'eks update-cluster-config')
    while [[ "$1" != --resources-vpc-config ]]; do shift; done
    jq --argjson u "$2" '. + $u' "$CONFIG" > "$CONFIG.next"; mv "$CONFIG.next" "$CONFIG"; echo update ;;
  'eks describe-update') echo Successful ;;
  'ecr describe-repositories') echo '{"repositories":[]}' ;;
esac
exit 0
EOF
cat > "$test_dir/bin/terraform" <<'EOF'
#!/usr/bin/env bash
echo "terraform $*" >> "$LOG"
case "$2 ${3:-}" in
  'state list') [[ "$1" != *cluster ]] || printf '%s' "$STATE" ;;
  'state pull') echo '{}' ;;
  'show '*) cat "$PLAN" ;;
esac
exit 0
EOF
cat > "$test_dir/bin/kubectl" <<'EOF'
#!/usr/bin/env bash
echo "kubectl $*" >> "$LOG"
if [[ "$*" == *'auth can-i'* ]]; then exit "$KUBE_AUTH"; fi
printf '%s' "$NAMESPACE"
EOF
printf '#!/usr/bin/env bash\necho 198.51.100.42\n' > "$test_dir/bin/curl"
cat > "$test_dir/bin/gh" <<'EOF'
#!/usr/bin/env bash
echo "$CI_RESULTADO"
EOF
chmod +x "$test_dir/bin/"*
export PATH="$test_dir/bin:$PATH"
novo() { : > "$LOG"; echo '{"endpointPublicAccess":false,"endpointPrivateAccess":true,"publicAccessCidrs":["0.0.0.0/0"]}' > "$CONFIG"; }
falha() { if "$@" > /dev/null 2>&1; then echo "ERRO: deveria falhar: $*" >&2; exit 1; fi; }
sem() { if grep -Eq -- "$1" "$LOG"; then echo "ERRO: chamada inesperada: $1" >&2; exit 1; fi; }
echo '{"resource_changes":[{"change":{"actions":["create"]}}]}' > "$PLAN"

novo; bash scripts/provision.sh plan > /dev/null
grep -q 'chdir=terraform/cluster plan' "$LOG"
sem ' apply |s3api (create|put)|update-cluster-config|kubectl'
echo 'PASS: homolog so planeja, sem criar nem alterar recursos.'

novo; BUCKET=missing bash scripts/provision.sh plan > /dev/null
sem ' apply |s3api (create|put)|backend-config'
[[ ! -e terraform/cluster/backend_override.tf ]]
echo 'PASS: conta nova recebe um plano sem criar o bucket.'

novo; BUCKET=denied falha bash scripts/provision.sh plan
sem ' plan '
echo 'PASS: acesso negado ao bucket interrompe.'

novo; bash scripts/provision.sh apply > /dev/null
grep -q 'chdir=terraform/cluster apply' "$LOG"; grep -q 'chdir=terraform/namespaces apply' "$LOG"
jq -e '.endpointPublicAccess == false' "$CONFIG" > /dev/null
echo 'PASS: main aplica cluster e namespaces e fecha o acesso temporario.'

novo; CLUSTERS='["oficina-academy"]' falha bash scripts/provision.sh apply
sem 'cluster apply'
novo; CLUSTERS='["oficina-academy"]' STATE='aws_eks_cluster.oficina' bash scripts/provision.sh apply > /dev/null
echo 'PASS: cluster de fora do estado bloqueia; cluster do proprio estado atualiza.'

novo; NAMESPACE=namespace/x falha bash scripts/provision.sh apply
sem 'namespaces apply'
jq -e '.endpointPublicAccess == false' "$CONFIG" > /dev/null
novo; KUBE_AUTH=1 falha bash scripts/provision.sh apply
sem 'namespaces apply'
echo 'PASS: namespace desconhecido ou falta de permissao bloqueia e fecha o acesso.'

echo '{"resource_changes":[{"change":{"actions":["delete","create"]}}]}' > "$PLAN"
novo; falha bash scripts/provision.sh plan
novo; falha bash -ec 'source scripts/terraform-safe-apply.sh; safe_apply terraform/cluster'
sem ' apply '
echo 'PASS: plano que remove ou substitui recursos e bloqueado.'

novo; FAKE_ACCOUNT=999999999999 falha bash scripts/provision.sh apply
sem 'terraform'
novo; falha bash scripts/provision.sh outro
echo 'PASS: conta ou modo incorreto interrompe antes do Terraform.'

export GITHUB_REPOSITORY=org/repo GITHUB_SHA=abc GITHUB_REF_NAME=main CI_TENTATIVAS=1 CI_INTERVALO=0
CI_RESULTADO=success bash scripts/aguardar-ci.sh validacao.yml > /dev/null
CI_RESULTADO=failure falha bash scripts/aguardar-ci.sh validacao.yml
CI_RESULTADO='' falha bash scripts/aguardar-ci.sh validacao.yml
echo 'PASS: deploy exige a validacao do mesmo commit.'
