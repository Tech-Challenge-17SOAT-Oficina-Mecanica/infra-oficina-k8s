#!/usr/bin/env bash
# Homologacao e producao usam o mesmo cluster, entao os deploys da API rodam um por vez.
# Cada branch tem a propria fila no GitHub; aqui uma execucao espera as que comecaram antes
# na outra branch. Assim, um deploy nunca cancela o do outro ambiente.
# Uso: bash scripts/aguardar-vez.sh docker-build-push.yml
set -euo pipefail
: "${GITHUB_REPOSITORY:?}" "${GITHUB_RUN_ID:?}"
workflow=$1
tentativas=${VEZ_TENTATIVAS:-240}
intervalo=${VEZ_INTERVALO:-15}
inicio=$(gh api "repos/$GITHUB_REPOSITORY/actions/runs/$GITHUB_RUN_ID" --jq .run_started_at)
for ((i = 0; i < tentativas; i++)); do
  execucoes=$(gh api --method GET "repos/$GITHUB_REPOSITORY/actions/workflows/$workflow/runs" -f per_page=100)
  anteriores=$(jq -r --arg inicio "$inicio" --argjson id "$GITHUB_RUN_ID" '
    [.workflow_runs[] | select(.status != "completed" and .id != $id)
      | select(.run_started_at < $inicio or (.run_started_at == $inicio and .id < $id)) | .id]
    | join(" ")' <<< "$execucoes")
  if [[ -z "$anteriores" ]]; then
    echo 'Nenhum deploy anterior em andamento.'
    exit 0
  fi
  echo "Aguardando deploy anterior: $anteriores"
  sleep "$intervalo"
done
echo '::error::Outro deploy nao terminou a tempo. Confira a execucao anterior e tente de novo.' >&2
exit 1
