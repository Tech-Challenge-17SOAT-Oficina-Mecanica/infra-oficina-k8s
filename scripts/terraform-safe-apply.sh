#!/usr/bin/env bash
# Helper: gera planos e aplica somente os que nao removem nem substituem recursos.
state_addresses() {
  local result
  if result=$(terraform -chdir="$1" state list 2>&1); then
    printf '%s\n' "$result"
  elif [[ "$result" != *'No state file was found'* && "$result" != *'No state file found'* ]]; then
    echo "$result" >&2
    return 1
  fi
}

verify_state_account() {
  terraform -chdir="$1" state pull | jq -e --arg account "$2" '
    all(.resources[]?.instances[]?.attributes.arn?;
      if type != "string" then true
      elif test("^arn:[^:]+:[^:]*:[^:]*:[0-9]{12}:") then
        (split(":")[4] == $account)
      else true end)' > /dev/null || {
    echo 'Estado invalido ou com recursos de outra conta; nao sera aplicado.' >&2
    return 1
  }
}

safe_plan() {
  local directory=$1
  terraform -chdir="$directory" validate || return 1
  terraform -chdir="$directory" plan -input=false -out=pipeline.tfplan || return 1
  if ! terraform -chdir="$directory" show -json pipeline.tfplan |
    jq -e 'all(.resource_changes[]?; .change.actions | index("delete") | not)' > /dev/null; then
    echo 'Plano bloqueado: remocao ou substituicao de recursos. Revise sem aplicar.' >&2
    return 1
  fi
}

safe_apply() {
  safe_plan "$1" || return 1
  terraform -chdir="$1" apply -input=false pipeline.tfplan
}
