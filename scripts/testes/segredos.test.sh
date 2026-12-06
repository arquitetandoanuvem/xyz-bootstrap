#!/usr/bin/env bash
set -euo pipefail

raiz="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
gitleaks="${GITLEAKS:-gitleaks}"
trabalho="$(mktemp -d)"
trap 'rm -rf "$trabalho"' EXIT
falhas=0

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

varrer() { "$gitleaks" dir --config "$raiz/.gitleaks.toml" --redact --no-banner --exit-code 1 "$1" > /dev/null 2>&1; }

mkdir -p "$trabalho/limpo" "$trabalho/chave" "$trabalho/token" "$trabalho/conexao"
cp "$raiz/politicas/bootstrap.rego" "$trabalho/limpo/"
afirmar "ids_de_papeis_publicos_nao_sao_segredo" varrer "$trabalho/limpo"

printf -- '-----BEGIN RSA PRIVATE KEY-----\n%s\n-----END RSA PRIVATE KEY-----\n' \
  "MIIEpAIBAAKCAQEA0Z3VS5JJcds3xfn/ygWyF8PbnGy0AHB7MaLF5hYqbz8i9Tl0" > "$trabalho/chave/app.pem"

printf 'GH_TOKEN=ghp_%s\n' "Zq8Wv1Lm3Nb5Xc7Rt9Yu2Io4Pa6Sd0Fg1Hj3K" > "$trabalho/token/vars.env"
printf 'conexao = "DefaultEndpointsProtocol=https;AccountName=stxyz;AccountKey=%s==;EndpointSuffix=core.windows.net"\n' \
  "kQ3vZ9pL2mX7wR4tY8uN1bV6cF0gH5jK3sD2aQ9eW7rT4yU1iO8pL6zX3cV5bN7mQ2wE4rT6yU8iO0pA1sD3fG5==" > "$trabalho/conexao/backend.tf"

if varrer "$trabalho/chave"; then afirmar "chave_privada_bloqueada" false; else afirmar "chave_privada_bloqueada" true; fi
if varrer "$trabalho/token"; then afirmar "token_do_github_bloqueado" false; else afirmar "token_do_github_bloqueado" true; fi
if varrer "$trabalho/conexao"; then afirmar "chave_da_storage_bloqueada" false; else afirmar "chave_da_storage_bloqueada" true; fi

if "$gitleaks" dir --config "$raiz/.gitleaks.toml" --redact --no-banner --exit-code 1 "$raiz" > /dev/null 2>&1; then
  afirmar "repositorio_sem_segredos" true
else
  afirmar "repositorio_sem_segredos" false
fi

[[ "$falhas" == 0 ]]
