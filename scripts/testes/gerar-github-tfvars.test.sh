#!/usr/bin/env bash
set -euo pipefail

aqui="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
script="$aqui/../gerar-github-tfvars.sh"
trabalho="$(mktemp -d)"
trap 'rm -rf "$trabalho"' EXIT
mkdir -p "$trabalho/bin"
cp "$aqui/gh-falso.sh" "$trabalho/bin/gh"
export GH_FALSO_REGISTRO="$trabalho/registro.log"
saida="$trabalho/github.auto.tfvars"
falhas=0

executar() {
  : > "$GH_FALSO_REGISTRO"
  rm -f "$saida"
  codigo=0
  PATH="$trabalho/bin:$PATH" bash "$script" "$@" > "$trabalho/log" 2>&1 || codigo=$?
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

esperado='github_owner = { nome = "empresa-xyz", id = 1000 }

repositorios = {
  bootstrap     = { nome = "xyz-bootstrap", id = 101 }
  landing_zones = { nome = "xyz-landing-zones", id = 102 }
  lz_aplicacao  = { nome = "xyz-lz-aplicacao", id = 103 }
  aplicacao     = { nome = "xyz-aplicacao", id = 104 }
}'

executar --owner empresa-xyz --saida "$saida"
afirmar "termina_com_sucesso" test "$codigo" -eq 0
afirmar "grava_ids_do_github" test "$(cat "$saida" 2>/dev/null)" == "$esperado"
afirmar "consulta_os_quatro_repositorios" test "$(grep -c "gh api repos/empresa-xyz/xyz-" "$GH_FALSO_REGISTRO")" -eq 4
afirmar "so_leitura_no_github" bash -c '! grep -qE "gh api -X|--input" "$0"' "$GH_FALSO_REGISTRO"

printf 'antigo\n' > "$trabalho/anterior"
export GH_FALSO_SEM_REPO=xyz-lz-aplicacao
cp "$trabalho/anterior" "$saida"
: > "$GH_FALSO_REGISTRO"
codigo=0
PATH="$trabalho/bin:$PATH" bash "$script" --owner empresa-xyz --saida "$saida" > "$trabalho/log" 2>&1 || codigo=$?
afirmar "falha_sem_repositorio" test "$codigo" -ne 0
afirmar "nao_altera_o_arquivo_quando_falha" test "$(cat "$saida")" == "antigo"
unset GH_FALSO_SEM_REPO

mkdir -p "$trabalho/repo/scripts" "$trabalho/repo/terraform"
cp "$script" "$trabalho/repo/scripts/"
: > "$GH_FALSO_REGISTRO"
PATH="$trabalho/bin:$PATH" bash "$trabalho/repo/scripts/gerar-github-tfvars.sh" --owner empresa-xyz > "$trabalho/log" 2>&1 || true
afirmar "sem_saida_grava_na_pasta_do_terraform" test "$(cat "$trabalho/repo/terraform/github.auto.tfvars" 2>/dev/null)" == "$esperado"

executar
afirmar "exige_owner" bash -c 'test "$0" -ne 0 && grep -q "uso:" "$1"' "$codigo" "$trabalho/log"

exit "$falhas"
