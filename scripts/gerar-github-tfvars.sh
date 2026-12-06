#!/usr/bin/env bash
set -euo pipefail

uso() {
  echo "uso: $0 --owner OWNER [--saida ARQUIVO]" >&2
  exit 2
}

owner=""
saida="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/terraform/github.auto.tfvars"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --owner) owner="${2:-}"; shift 2 ;;
    --saida) saida="${2:-}"; shift 2 ;;
    *) uso ;;
  esac
done
[[ -n "$owner" && -n "$saida" ]] || uso

declare -A chave=(
  [xyz-bootstrap]=bootstrap
  [xyz-landing-zones]=landing_zones
  [xyz-lz-aplicacao]=lz_aplicacao
  [xyz-aplicacao]=aplicacao
)
ordem=(xyz-bootstrap xyz-landing-zones xyz-lz-aplicacao xyz-aplicacao)

owner_id=""
linhas=""
for repo in "${ordem[@]}"; do
  if ! ids="$(gh api "repos/$owner/$repo" --jq '"\(.id) \(.owner.id)"')"; then
    echo "repositório $owner/$repo não encontrado" >&2
    exit 1
  fi
  read -r repo_id dono_id <<< "$ids"
  [[ "$repo_id" =~ ^[0-9]+$ && "$dono_id" =~ ^[0-9]+$ ]] || { echo "IDs inválidos para $owner/$repo" >&2; exit 1; }
  if [[ -n "$owner_id" && "$owner_id" != "$dono_id" ]]; then
    echo "$owner/$repo pertence a outro owner" >&2
    exit 1
  fi
  owner_id="$dono_id"
  linhas+="$(printf '  %-13s = { nome = "%s", id = %s }' "${chave[$repo]}" "$repo" "$repo_id")"$'\n'
done

temporario="$(mktemp "$(dirname "$saida")/.github.tfvars.XXXXXX")"
trap 'rm -f "$temporario"' EXIT
{
  printf 'github_owner = { nome = "%s", id = %s }\n\n' "$owner" "$owner_id"
  printf 'repositorios = {\n%s}\n' "$linhas"
} > "$temporario"
mv "$temporario" "$saida"
trap - EXIT
echo "gravado: $saida"
