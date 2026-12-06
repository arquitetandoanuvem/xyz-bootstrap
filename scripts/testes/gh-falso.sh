#!/usr/bin/env bash
set -euo pipefail

registro="${GH_FALSO_REGISTRO:?}"
entrada=""
if [[ " $* " == *" --input - "* ]]; then
  entrada="$(cat)"
fi
printf '%s\n' "gh $*" >> "$registro"
if [[ -n "$entrada" ]]; then
  printf '%s\n' "$entrada" | jq -c . | sed 's/^/  json: /' >> "$registro"
fi

if [[ -n "${GH_FALSO_SEM_REPO:-}" && "$*" == "api repos/"*"/${GH_FALSO_SEM_REPO} --jq "* ]]; then
  exit 1
fi

case "$*" in
  "repo view "*) exit 1 ;;
  "api user --jq .id") echo 999 ;;
  "api user --jq .login") echo rafa ;;
  "api repos/empresa-xyz/xyz-bootstrap --jq "*) echo "101 1000" ;;
  "api repos/empresa-xyz/xyz-landing-zones --jq "*) echo "102 1000" ;;
  "api repos/empresa-xyz/xyz-lz-aplicacao --jq "*) echo "103 1000" ;;
  "api repos/empresa-xyz/xyz-aplicacao --jq "*) echo "104 1000" ;;
  "api repos/"*"/rulesets --jq "*) echo "" ;;
  "api repos/"*"/contents/README.md"*" --jq "*) exit 1 ;;
  "api -X PATCH repos/empresa-xyz/xyz-"*" --input -")
    if [[ "${GH_FALSO_SEM_GHAS:-0}" == 1 && "$entrada" == *secret_scanning* ]]; then exit 1; fi ;;
  "api -X PUT repos/empresa-xyz/xyz-"*"/environments/"*" --input -")
    if [[ "${GH_FALSO_SEM_REVISOR:-0}" == 1 && "$entrada" == *reviewers* ]]; then exit 1; fi ;;
esac
exit 0
