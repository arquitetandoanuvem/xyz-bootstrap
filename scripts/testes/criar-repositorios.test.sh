#!/usr/bin/env bash
set -euo pipefail

aqui="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
script="$aqui/../criar-repositorios.sh"
trabalho="$(mktemp -d)"
trap 'rm -rf "$trabalho"' EXIT
mkdir -p "$trabalho/bin"
cp "$aqui/gh-falso.sh" "$trabalho/bin/gh"
falhas=0

executar() {
  export GH_FALSO_REGISTRO="$trabalho/registro.log"
  : > "$GH_FALSO_REGISTRO"
  codigo=0
  PATH="$trabalho/bin:$PATH" bash "$script" "$@" --tfvars "$trabalho/github.auto.tfvars" > "$trabalho/saida.log" 2>&1 || codigo=$?
}

afirmar() {
  local nome="$1"
  shift
  if "$@"; then
    printf 'ok    %s\n' "$nome"
  else
    printf 'FALHA %s\n' "$nome"
    falhas=$((falhas + 1))
  fi
}

contem() { grep -qF -- "$1" "$trabalho/registro.log"; }
nao_contem() { ! grep -qF -- "$1" "$trabalho/registro.log"; }
conta() { [[ "$(grep -cF -- "$1" "$trabalho/registro.log")" == "$2" ]]; }
saida_contem() { grep -qF -- "$1" "$trabalho/saida.log"; }

executar --owner empresa-xyz
afirmar "termina_com_sucesso" test "$codigo" -eq 0

afirmar "todos_publicos" bash -c '
  [[ "$(grep -c "gh repo create .* --public" "$0")" == 4 ]] && ! grep -q -- "--private" "$0"' "$trabalho/registro.log"

afirmar "sem_wiki_e_so_squash" bash -c '
  j="$(grep -A1 "gh api -X PATCH repos/empresa-xyz/xyz-bootstrap --input -" "$0" | grep "has_wiki" | sed "s/^  json: //")"
  [[ "$(jq -r "[.has_wiki, .allow_merge_commit, .allow_rebase_merge, .allow_squash_merge, .delete_branch_on_merge] | @csv" <<< "$j")" == "false,false,false,true,true" ]]' "$trabalho/registro.log"

afirmar "pr_so_de_colaboradores" bash -c '
  [[ "$(grep -A1 -- "-H X-GitHub-Api-Version: 2026-03-10 -X PATCH repos/empresa-xyz/xyz-[a-z-]* --input -" "$0" | grep -c "\"pull_request_creation_policy\":\"collaborators_only\"")" == 4 ]]' "$trabalho/registro.log"

afirmar "interacoes_so_de_colaboradores" bash -c '
  [[ "$(grep -A1 "PUT repos/empresa-xyz/xyz-[a-z-]*/interaction-limits --input -" "$0" | grep -c "\"limit\":\"collaborators_only\",\"expiry\":\"six_months\"")" == 4 ]]' "$trabalho/registro.log"

afirmar "alertas_e_correcoes_do_dependabot" conta "/vulnerability-alerts" 4
afirmar "correcoes_automaticas" conta "/automated-security-fixes" 4

afirmar "varredura_de_segredos_em_todos" bash -c '
  [[ "$(grep -A1 "gh api -X PATCH repos/empresa-xyz/xyz-[a-z-]* --input -" "$0" | grep -c "\"secret_scanning_push_protection\":{\"status\":\"enabled\"}")" == 4 ]]' "$trabalho/registro.log"

afirmar "relato_privado_de_vulnerabilidade_em_todos" conta "/private-vulnerability-reporting" 4

afirmar "token_do_workflow_so_leitura" bash -c '
  [[ "$(grep -A1 "/actions/permissions/workflow --input -" "$0" | grep -c "\"default_workflow_permissions\":\"read\".*\"can_approve_pull_request_reviews\":false\|\"can_approve_pull_request_reviews\":false.*\"default_workflow_permissions\":\"read\"")" == 4 ]]' "$trabalho/registro.log"

afirmar "acoes_selecionadas_e_fixadas_por_sha" bash -c '
  [[ "$(grep -A1 "/actions/permissions --input -" "$0" | grep -c "\"sha_pinning_required\":true")" == 4 ]] &&
  [[ "$(grep -A1 "/actions/permissions --input -" "$0" | grep -c "\"allowed_actions\":\"selected\"")" == 4 ]]' "$trabalho/registro.log"

afirmar "aprovacao_de_fork_em_todos" bash -c '
  [[ "$(grep -A1 "/actions/permissions/fork-pr-contributor-approval --input -" "$0" | grep -c "all_external_contributors")" == 4 ]]' "$trabalho/registro.log"

afirmar "environments_por_repositorio" bash -c '
  for e in xyz-bootstrap/environments/release xyz-landing-zones/environments/producao xyz-landing-zones/environments/destruicao xyz-landing-zones/environments/release xyz-lz-aplicacao/environments/producao xyz-lz-aplicacao/environments/destruicao xyz-aplicacao/environments/release; do
    grep -q "PUT repos/empresa-xyz/$e --input -" "$0" || exit 1
  done
  [[ "$(grep -c "/environments/[a-z]* --input -" "$0")" == 7 ]]' "$trabalho/registro.log"

afirmar "environments_so_da_main" bash -c '
  [[ "$(grep -c "deployment-branch-policies -f name=main -f type=branch" "$0")" == 7 ]]' "$trabalho/registro.log"

afirmar "revisor_em_producao_e_destruicao" bash -c '
  [[ "$(grep -A1 -E "/environments/(producao|destruicao) --input -" "$0" | grep -c "\"reviewers\":\[{\"type\":\"User\",\"id\":999}\]")" == 4 ]] &&
  ! grep -A1 "/environments/release --input -" "$0" | grep -q reviewers' "$trabalho/registro.log"

afirmar "main_criada_antes_da_protecao" bash -c '
  c="$(grep -n "xyz-landing-zones/contents/README.md -X PUT\|PUT repos/empresa-xyz/xyz-landing-zones/contents/README.md" "$0" | head -1 | cut -d: -f1)"
  r="$(grep -n "repos/empresa-xyz/xyz-landing-zones/rulesets" "$0" | tail -1 | cut -d: -f1)"
  [[ -n "$c" && -n "$r" && "$c" -lt "$r" ]]' "$trabalho/registro.log"

regra() { grep -A1 "POST repos/empresa-xyz/$1/rulesets --input -" "$trabalho/registro.log" | grep "json:" | sed "s/^  json: //" | jq -c "select(.name == \"$2\")"; }

afirmar "protecao_sem_bypass" bash -c '
  j="$1"
  [[ "$(jq -r ".target, .enforcement, (.conditions.ref_name.include | join(\",\"))" <<< "$j" | paste -sd" ")" == "branch active refs/heads/main" ]] &&
  [[ "$(jq -r "[.rules[].type] | sort | join(\",\")" <<< "$j")" == "deletion,non_fast_forward,pull_request,required_linear_history" ]] &&
  [[ "$(jq -r "(.rules[] | select(.type==\"pull_request\") | .parameters) | [.required_approving_review_count, .required_review_thread_resolution, (.allowed_merge_methods|join(\",\"))] | @csv" <<< "$j")" == "0,true,\"squash\"" ]] &&
  [[ "$(jq -r ".bypass_actors | length" <<< "$j")" == 0 ]]' _ "$(regra xyz-landing-zones protecao-main)"

afirmar "revisao_com_bypass_do_dono_so_por_pr" bash -c '
  j="$1"
  [[ "$(jq -r "[.rules[].type] | join(\",\")" <<< "$j")" == "pull_request" ]] &&
  [[ "$(jq -r "(.rules[0].parameters) | [.required_approving_review_count, .dismiss_stale_reviews_on_push, .require_code_owner_review, .require_last_push_approval] | @csv" <<< "$j")" == "1,true,true,true" ]] &&
  [[ "$(jq -c ".bypass_actors" <<< "$j")" == "[{\"actor_id\":5,\"actor_type\":\"RepositoryRole\",\"bypass_mode\":\"pull_request\"}]" ]]' _ "$(regra xyz-landing-zones revisao-main)"

afirmar "checks_obrigatorios_no_bootstrap" bash -c '
  j="$1"
  [[ "$(jq -r "(.rules[] | select(.type==\"required_status_checks\") | .parameters.required_status_checks | map(.context) | sort | join(\",\"))" <<< "$j")" == "checkov,politicas,runner,scripts,segredos,terraform,workflows" ]]' _ "$(regra xyz-bootstrap protecao-main)"

afirmar "tfvars_com_ids" bash -c '
  grep -q "github_owner = { nome = \"empresa-xyz\", id = 1000 }" "$0" &&
  grep -q "lz_aplicacao  = { nome = \"xyz-lz-aplicacao\", id = 103 }" "$0"' "$trabalho/github.auto.tfvars"

afirmar "nenhum_segredo_nem_deploy_key" nao_contem "/keys"
afirmar "nenhum_runner_no_publico" nao_contem "xyz-aplicacao/actions/runners"

executar --owner empresa-xyz --aprovacoes 0
afirmar "sem_regra_de_revisao_com_zero_aprovacoes" test -z "$(regra xyz-aplicacao revisao-main)"
afirmar "protecao_mantida_com_zero_aprovacoes" test -n "$(regra xyz-aplicacao protecao-main)"

export GH_FALSO_SEM_GHAS=1
executar --owner empresa-xyz
afirmar "para_sem_varredura_de_segredos" test "$codigo" -ne 0
unset GH_FALSO_SEM_GHAS

export GH_FALSO_SEM_REVISOR=1
executar --owner empresa-xyz
afirmar "para_sem_revisor_obrigatorio" test "$codigo" -ne 0
unset GH_FALSO_SEM_REVISOR

if PATH="$trabalho/bin:$PATH" bash "$script" > "$trabalho/saida.log" 2>&1; then
  afirmar "exige_owner" false
else
  afirmar "exige_owner" saida_contem "uso:"
fi

if PATH="$trabalho/bin:$PATH" bash "$script" --owner empresa-xyz --aprovacoes x > "$trabalho/saida.log" 2>&1; then
  afirmar "aprovacoes_numericas" false
else
  afirmar "aprovacoes_numericas" true
fi

[[ "$falhas" == 0 ]]
