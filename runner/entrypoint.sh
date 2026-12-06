#!/usr/bin/env bash
set -euo pipefail

: "${GITHUB_REPOSITORIO:?}" "${GITHUB_APP_ID:?}" "${GITHUB_APP_INSTALLATION_ID:?}" "${GITHUB_APP_CHAVE:?}" "${RUNNER_ROTULOS:?}"

api="https://api.github.com"
b64url() { openssl base64 -A | tr '+/' '-_' | tr -d '='; }

chave="$(mktemp)"
trap 'rm -f "$chave"' EXIT
chmod 600 "$chave"
printf '%s\n' "$GITHUB_APP_CHAVE" > "$chave"
unset GITHUB_APP_CHAVE

agora="$(date +%s)"
cabecalho="$(printf '{"alg":"RS256","typ":"JWT"}' | b64url)"
carga="$(printf '{"iat":%d,"exp":%d,"iss":"%s"}' "$((agora - 60))" "$((agora + 540))" "$GITHUB_APP_ID" | b64url)"
assinatura="$(printf '%s.%s' "$cabecalho" "$carga" | openssl dgst -sha256 -sign "$chave" | b64url)"
rm -f "$chave"
jwt="$cabecalho.$carga.$assinatura"

token="$(curl -fsSL -X POST \
  -H "Authorization: Bearer $jwt" -H "Accept: application/vnd.github+json" -H "X-GitHub-Api-Version: 2022-11-28" \
  "$api/app/installations/$GITHUB_APP_INSTALLATION_ID/access_tokens" | jq -r '.token')"
unset jwt

nome="${RUNNER_PREFIXO:-xyz}-$(hostname)"
corpo="$(jq -n --arg nome "$nome" --arg rotulos "self-hosted,${RUNNER_ROTULOS}" \
  '{name: $nome, runner_group_id: 1, labels: ($rotulos | split(",")), work_folder: "_work"}')"

jit="$(curl -fsSL -X POST \
  -H "Authorization: Bearer $token" -H "Accept: application/vnd.github+json" -H "X-GitHub-Api-Version: 2022-11-28" \
  "$api/repos/$GITHUB_REPOSITORIO/actions/runners/generate-jitconfig" -d "$corpo" | jq -r '.encoded_jit_config')"
unset token

exec ./run.sh --jitconfig "$jit"
