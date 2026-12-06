#!/usr/bin/env bash
set -euo pipefail

uso() {
  echo "uso: $0 --owner OWNER [--aprovacoes N]" >&2
  exit 2
}

owner=""
aprovacoes=1
while [[ $# -gt 0 ]]; do
  case "$1" in
    --owner) owner="${2:-}"; shift 2 ;;
    --aprovacoes) aprovacoes="${2:-}"; shift 2 ;;
    *) uso ;;
  esac
done
[[ -n "$owner" ]] || uso
[[ "$aprovacoes" =~ ^[0-9]+$ ]] || uso

declare -A environments=(
  [xyz-bootstrap]="release"
  [xyz-landing-zones]="producao destruicao release"
  [xyz-lz-aplicacao]="producao destruicao"
  [xyz-aplicacao]="release"
)
declare -A checks=(
  [xyz-bootstrap]="terraform checkov politicas runner scripts segredos workflows"
)
declare -A chave_tfvars=(
  [xyz-bootstrap]=bootstrap
  [xyz-landing-zones]=landing_zones
  [xyz-lz-aplicacao]=lz_aplicacao
  [xyz-aplicacao]=aplicacao
)
ordem=(xyz-bootstrap xyz-landing-zones xyz-lz-aplicacao xyz-aplicacao)
acoes_permitidas='[
  "azure/login@*",
<<<<<<< HEAD
  "aquasecurity/setup-trivy@*",
=======
>>>>>>> 3576dde3b4799b48b80cc7bfd0b854521d070317
  "aquasecurity/trivy-action@*",
  "bridgecrewio/checkov-action@*",
  "docker/build-push-action@*",
  "docker/login-action@*",
  "docker/setup-buildx-action@*",
  "fluxcd/flux2/action@*",
  "hadolint/hadolint-action@*",
  "hashicorp/setup-terraform@*",
  "open-policy-agent/setup-opa@*",
  "terraform-linters/setup-tflint@*"
]'

aviso() { echo "aviso: $*" >&2; }

api_json() {
  local metodo="$1" caminho="$2" corpo="$3"
  gh api -X "$metodo" "$caminho" --input - <<< "$corpo" > /dev/null
}

revisor_id="$(gh api user --jq .id)"

criar_repositorio() {
  local completo="$owner/$1"
  if gh repo view "$completo" > /dev/null 2>&1; then
    echo "existe: $completo"
  else
    gh repo create "$completo" --public --description "Empresa XYZ: $1" --disable-wiki > /dev/null
    echo "criado: $completo (público)"
  fi
}

configurar_repositorio() {
  local completo="$owner/$1"
  api_json PATCH "repos/$completo" "$(jq -n '{
    has_wiki: false,
    has_projects: false,
    allow_merge_commit: false,
    allow_rebase_merge: false,
    allow_squash_merge: true,
    allow_auto_merge: false,
    delete_branch_on_merge: true,
    squash_merge_commit_title: "PR_TITLE",
    squash_merge_commit_message: "PR_BODY"
  }')"

  gh api -H "X-GitHub-Api-Version: 2026-03-10" -X PATCH "repos/$completo" --input - \
    <<< '{"has_pull_requests":true,"pull_request_creation_policy":"collaborators_only"}' > /dev/null
  api_json PUT "repos/$completo/interaction-limits" '{"limit":"collaborators_only","expiry":"six_months"}'

  gh api -X PUT "repos/$completo/vulnerability-alerts" > /dev/null
  gh api -X PUT "repos/$completo/automated-security-fixes" > /dev/null

  api_json PATCH "repos/$completo" "$(jq -n '{security_and_analysis: {
    secret_scanning: {status: "enabled"},
    secret_scanning_push_protection: {status: "enabled"}
  }}')"
  gh api -X PUT "repos/$completo/private-vulnerability-reporting" > /dev/null
}

configurar_actions() {
  local completo="$owner/$1"
  api_json PUT "repos/$completo/actions/permissions" \
    '{"enabled":true,"allowed_actions":"selected","sha_pinning_required":true}'
  api_json PUT "repos/$completo/actions/permissions/selected-actions" \
    "$(jq -n --argjson p "$acoes_permitidas" '{github_owned_allowed: true, verified_allowed: false, patterns_allowed: $p}')"
  api_json PUT "repos/$completo/actions/permissions/workflow" \
    '{"default_workflow_permissions":"read","can_approve_pull_request_reviews":false}'
  api_json PUT "repos/$completo/actions/permissions/fork-pr-contributor-approval" \
    '{"approval_policy":"all_external_contributors"}'
}

configurar_environments() {
  local repo="$1" completo="$owner/$1" env corpo
  for env in ${environments[$repo]}; do
    if [[ "$env" == release ]]; then
      corpo='{"deployment_branch_policy":{"protected_branches":false,"custom_branch_policies":true}}'
    else
      corpo="$(jq -nc --argjson id "$revisor_id" '{
        deployment_branch_policy: {protected_branches: false, custom_branch_policies: true},
        reviewers: [{type: "User", id: $id}],
        prevent_self_review: false
      }')"
    fi
    api_json PUT "repos/$completo/environments/$env" "$corpo"
    gh api -X POST "repos/$completo/environments/$env/deployment-branch-policies" -f name=main -f type=branch > /dev/null 2>&1 \
      || aviso "política de branch main já existe em $completo/$env"
  done
}

garantir_main() {
  local completo="$owner/$1"
  if ! gh api "repos/$completo/contents/README.md" --jq .sha > /dev/null 2>&1; then
    gh api -X PUT "repos/$completo/contents/README.md" \
      -f message="Repositório inicial" \
      -f content="$(printf '# %s\n' "$1" | base64 | tr -d '\n')" \
      -f branch=main > /dev/null
  fi
}

gravar_ruleset() {
  local completo="$1" nome="$2" corpo="$3" existente
  existente="$(gh api "repos/$completo/rulesets" --jq ".[] | select(.name == \"$nome\") | .id")"
  if [[ -n "$existente" ]]; then
    api_json PUT "repos/$completo/rulesets/$existente" "$corpo"
  else
    api_json POST "repos/$completo/rulesets" "$corpo"
  fi
}

remover_ruleset() {
  local completo="$1" nome="$2" existente
  existente="$(gh api "repos/$completo/rulesets" --jq ".[] | select(.name == \"$nome\") | .id")"
  if [[ -n "$existente" ]]; then
    gh api -X DELETE "repos/$completo/rulesets/$existente" > /dev/null
  fi
}

ruleset() {
  jq -n --arg nome "$1" --argjson bypass "$2" --argjson regras "$3" '{
    name: $nome,
    target: "branch",
    enforcement: "active",
    bypass_actors: $bypass,
    conditions: {ref_name: {include: ["refs/heads/main"], exclude: []}},
    rules: $regras
  }'
}

proteger_main() {
  local repo="$1" completo="$owner/$1" regras revisao
  regras="$(jq -n '[
    {type: "deletion"},
    {type: "non_fast_forward"},
    {type: "required_linear_history"},
    {type: "pull_request", parameters: {
      required_approving_review_count: 0,
      dismiss_stale_reviews_on_push: true,
      require_code_owner_review: false,
      require_last_push_approval: false,
      required_review_thread_resolution: true,
      allowed_merge_methods: ["squash"]
    }}
  ]')"
  if [[ -n "${checks[$repo]:-}" ]]; then
    regras="$(jq --arg c "${checks[$repo]}" '. + [{type: "required_status_checks", parameters: {
      strict_required_status_checks_policy: true,
      do_not_enforce_on_create: false,
      required_status_checks: ($c | split(" ") | map({context: .}))
    }}]' <<< "$regras")"
  fi
  gravar_ruleset "$completo" protecao-main "$(ruleset protecao-main '[]' "$regras")"

  if [[ "$aprovacoes" -eq 0 ]]; then
    remover_ruleset "$completo" revisao-main
    return
  fi
  revisao="$(jq -n --argjson n "$aprovacoes" '[
    {type: "pull_request", parameters: {
      required_approving_review_count: $n,
      dismiss_stale_reviews_on_push: true,
      require_code_owner_review: true,
      require_last_push_approval: true,
      required_review_thread_resolution: true,
      allowed_merge_methods: ["squash"]
    }}
  ]')"
  gravar_ruleset "$completo" revisao-main \
    "$(ruleset revisao-main '[{"actor_id":5,"actor_type":"RepositoryRole","bypass_mode":"pull_request"}]' "$revisao")"
}

for repo in "${ordem[@]}"; do
  criar_repositorio "$repo"
  configurar_repositorio "$repo"
  configurar_actions "$repo"
  configurar_environments "$repo"
  garantir_main "$repo"
  proteger_main "$repo"
done

echo
echo "github_owner = { nome = \"$owner\", id = $(gh api "repos/$owner/xyz-bootstrap" --jq '"\(.id) \(.owner.id)"' | cut -d' ' -f2) }"
echo
echo "repositorios = {"
for repo in "${ordem[@]}"; do
  id="$(gh api "repos/$owner/$repo" --jq '"\(.id) \(.owner.id)"' | cut -d' ' -f1)"
  printf '  %-13s = { nome = "%s", id = %s }\n' "${chave_tfvars[$repo]}" "$repo" "$id"
done
echo "}"

