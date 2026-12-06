# xyz-bootstrap

Contas das pipelines, federação com o GitHub, estado privado do Terraform e o runner próprio da Empresa XYZ na Azure. É o único repositório aplicado à mão, por um administrador. A spec está em [specs/01-xyz-bootstrap.md](specs/01-xyz-bootstrap.md).

## Estrutura

| Pasta | Conteúdo |
|---|---|
| `terraform/` | Configuração raiz e `tests/` (`terraform test` com provedores simulados) |
| `politicas/` | Regras OPA aplicadas ao plano (`conftest`) e os seus testes (`opa test`) |
| `runner/` | Imagem do runner sobre `ghcr.io/actions/actions-runner` |
| `scripts/` | Criação e proteção dos repositórios no GitHub com o `gh`, e o seu teste |
| `.github/workflows/` | `validacao` (gates de todo PR) e `runner-imagem` (build, Trivy, GHCR e `az acr import`) |

## Pré-requisitos

- Owner na assinatura e o papel Groups Administrator no Entra ID, com MFA (e PIM, se houver).
- Azure Cloud Shell com Terraform 1.11 ou mais novo, `conftest`, `gh` e `jq`.
- O GitHub App do runner e a sua chave privada (seção abaixo).

## Repositórios no GitHub

```bash
gh auth login --hostname github.com --git-protocol https --web
gh auth setup-git
bash scripts/criar-repositorios.sh --owner <owner> [--aprovacoes N]
```

O script é idempotente e, para cada um dos quatro repositórios:

- cria o repositório público, sem wiki;
- só colaboradores do projeto (quem tem acesso de escrita) podem abrir PR; issues, comentários e PRs de quem não é colaborador ficam bloqueados por 6 meses (limite máximo do GitHub; rode o script de novo para renovar);
- aceita só squash merge e apaga a branch depois do merge;
- liga os alertas e as correções automáticas do Dependabot;
- liga a varredura de segredos com bloqueio de push e o relato privado de vulnerabilidades;
- no Actions, libera só as actions do GitHub e as da lista do script, exige que sejam fixadas por SHA, deixa o token do workflow só com leitura e sem poder aprovar PR, e exige aprovação para workflows de qualquer contribuidor externo;
- cria os environments (`producao` e `destruicao` com você como revisor; `release` sem revisor), todos só para a main;
- cria a main com um README e a protege com duas regras: `protecao-main`, sem exceções para ninguém (sem exclusão, sem force push, histórico linear, PR obrigatório, conversas resolvidas, só squash e, no `xyz-bootstrap`, os checks do `validacao`), e `revisao-main`, com N aprovações (padrão 1), revisão do CODEOWNERS e nova aprovação depois do último push;

O dono do repositório (papel admin) tem bypass só na `revisao-main` e só pelo PR: ele faz o merge do próprio PR sem esperar revisor, mas não faz push direto na main e continua sujeito a tudo da `protecao-main`, inclusive os checks. O GitHub registra cada uso do bypass. Para não exigir aprovação de ninguém, use `--aprovacoes 0`, que remove a `revisao-main`.

No fim, o script imprime `github_owner` e `repositorios` prontos para o `terraform.tfvars`.

O conteúdo deste pacote entra no `xyz-bootstrap` por PR, passando pelos gates:

```bash
git clone https://github.com/<owner>/xyz-bootstrap.git && cd xyz-bootstrap
git switch -c bootstrap-inicial
cp -r ../pacote/xyz-bootstrap/. .
git add . && git commit -m "Bootstrap inicial" && git push -u origin bootstrap-inicial
gh pr create --fill
```

## GitHub App do runner e chave privada

1. Em Settings > Developer settings > GitHub Apps > New GitHub App, da organização dona dos repositórios (ou da conta pessoal):
   - nome único, por exemplo `xyz-runner-<owner>`, e qualquer Homepage URL (pode ser a do `xyz-bootstrap`);
   - Webhook: desmarque Active;
   - Repository permissions: Administration em Read and write e Actions em Read-only (Metadata fica em Read-only automaticamente); nenhuma outra;
   - Where can this GitHub App be installed: Only on this account.
2. Anote o App ID, que aparece no topo da página do App.
3. Em Private keys, clique em Generate a private key. O navegador baixa um arquivo `.pem`; o GitHub não guarda a chave, então ela só existe nesse arquivo.
4. Em Install App, instale na conta ou organização escolhendo Only select repositories: `xyz-landing-zones` e `xyz-lz-aplicacao`. O número no fim da URL da instalação (`.../installations/<número>`) é o `installation_id`. Os dois valores vão em `github_app` no `terraform.tfvars`.
5. Leve o `.pem` ao Cloud Shell (Manage files > Upload) e confira que é a chave mostrada pelo GitHub em Private keys:

   ```bash
   openssl rsa -in ~/xyz-runner.pem -pubout -outform DER | openssl sha256 -binary | openssl base64
   ```

6. Use a chave só pela variável de ambiente e apague o arquivo depois do apply, porque o home do Cloud Shell fica guardado num file share:

   ```bash
   export TF_VAR_github_app_chave_privada="$(cat ~/xyz-runner.pem)"
   ```

   Depois do apply: `shred -u ~/xyz-runner.pem` e apague também a cópia baixada no seu computador. A chave fica só no Key Vault do CI/CD. Para os applies seguintes, ou guarde a chave num gerenciador de senhas, ou gere uma nova e siga a rotação (fim deste README).

O `.pem` nunca vai para o Git: o `.gitignore` bloqueia `*.pem`, e o `gitleaks` barra uma chave privada em qualquer arquivo.

## Primeiro uso

```bash
cd terraform
cp terraform.tfvars.exemplo terraform.tfvars
export TF_VAR_github_app_chave_privada="$(cat ~/xyz-runner.pem)"
export TF_VAR_ips_administracao="[\"$(curl -fsS https://ifconfig.me)\"]"

cat > backend_override.tf <<'EOF'
terraform {
  backend "local" {}
}
EOF

terraform init
terraform plan -out etapa1.plan
terraform show -json etapa1.plan > plano.json
conftest test plano.json -p ../politicas/
terraform apply etapa1.plan
```

Os grupos `grp-xyz-seguranca`, `grp-xyz-aplicacao` e `grp-xyz-plataforma` são criados neste apply; os object IDs saem em `terraform output grupos`, para o `xyz-landing-zones`. O Terraform não gerencia os membros: inclua as pessoas pelo portal ou por `az ad group member add`.

`ips_administracao` também fica fora do `terraform.tfvars`: o Terraform dá preferência ao arquivo sobre `TF_VAR_*`, então uma linha `ips_administracao = []` no arquivo anularia o `export`. Confira o valor efetivo com `echo 'var.ips_administracao' | terraform console`.

A variável `github_app_chave_privada` está declarada em `variables.tf`, mas de propósito não aparece no `terraform.tfvars.exemplo`: ela só entra por `TF_VAR_github_app_chave_privada`, para que a chave nunca fique gravada num arquivo de variáveis. A chave do App é uma variável efêmera: ela não fica no plano nem no estado e precisa estar no ambiente também no `apply`. Se o apply falhar por uma permissão recém-atribuída (Key Vault ou blob), espere alguns minutos e repita plan, conftest e apply.

Migração do estado para o container `tfstate-bootstrap`:

```bash
terraform output -json backend_hcl | jq -r .bootstrap | sed 's/terraform.tfstate/bootstrap.tfstate/' > backend.hcl
rm backend_override.tf
terraform init -migrate-state -backend-config=backend.hcl
rm -f terraform.tfstate terraform.tfstate.backup
```

Imagem do runner e jobs:

1. Cadastre os segredos do `xyz-bootstrap` no environment `release`, direto do Terraform para o GitHub, sem arquivo intermediário:
   ```bash
   terraform output -json segredos_github \
     | jq -r '.bootstrap | to_entries[] | "\(.key)=\(.value)"' \
     | while IFS='=' read -r nome valor; do
         printf '%s' "$valor" | gh secret set "$nome" -R <owner>/xyz-bootstrap --env release
       done
   gh secret list -R <owner>/xyz-bootstrap --env release
   ```
2. Rode o workflow `runner-imagem`; a tag sai no resumo do job.
3. Informe `runner_imagem_tag` no `terraform.tfvars` e aplique de novo (plan, conftest, apply).
4. Aplique mais uma vez com `TF_VAR_ips_administracao='[]'`.

Nos demais repositórios:

- Segredos de `terraform output -json segredos_github`, uma chave por repositório: `AZURE_CLIENT_ID_APPLY` e `AZURE_CLIENT_ID_IMAGENS` só nos environments `producao`, `destruicao` e `release`; `AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID` e `AZURE_CLIENT_ID_PLAN` como segredos do repositório, porque o plan dos PRs não roda em environment.
- `backend.hcl` de `terraform output -json backend_hcl`, ajustando `key` por etapa.
- Environments e proteção da main já criados pelo script; os checks obrigatórios de cada repositório entram no ruleset quando os workflows dele existirem.

Toda execução posterior segue o mesmo caminho: `ips_administracao` com o IP da sessão, plan, conftest, apply e, no fim, `ips_administracao = []`.

## Proteção do Key Vault (desligada durante os testes)

Enquanto o bootstrap está em teste, `key_vault_protegido = false`: o Key Vault nasce sem purge protection, com 7 dias de recuperação e sem `prevent_destroy`, e o `terraform destroy` o apaga e libera o nome na hora. Depois de comprovado o funcionamento, `key_vault_protegido = true` liga purge protection e 90 dias de recuperação. A Azure não deixa desligar purge protection depois de ligada, então essa troca é definitiva para aquele vault.

Um vault apagado enquanto estava protegido fica 90 dias em soft delete com o nome reservado (`az keyvault list-deleted`). Para subir o bootstrap de novo nesse período, use `key_vault_geracao = 2` (ou o próximo número): o vault ganha um nome novo, `kv-xyz-cicd-brs-<sufixo>02`.

## Passagem das zonas DNS para o hub

Depois que a etapa 2.2 do `xyz-landing-zones` criar as zonas `privatelink.*` em `rg-xyz-lz-rede-brs`, numa janela sem pipelines rodando:

```bash
terraform plan -var dns_no_hub=true -out etapa1.plan
terraform show -json etapa1.plan > plano.json
conftest test plano.json -p ../politicas/
terraform apply etapa1.plan
```

Depois, grave `dns_no_hub = true` no `terraform.tfvars`.

## Validação local

```bash
cd terraform
terraform fmt -check -recursive
terraform init -backend=false
terraform validate
tflint --init --config="$PWD/../.tflint.hcl" && tflint --config="$PWD/../.tflint.hcl"
terraform test
cd ..
checkov -d . --config-file .checkov.yaml
opa test politicas/ -v
shellcheck runner/entrypoint.sh scripts/criar-repositorios.sh scripts/testes/*.sh
bash scripts/testes/criar-repositorios.test.sh
bash scripts/testes/segredos.test.sh
gitleaks git --config .gitleaks.toml --redact .
conftest test .github/workflows/*.yml -p politicas/ --namespace workflows
zizmor .github/workflows/
hadolint -c .hadolint.yaml runner/Dockerfile
```

## Repositório público: o que impede vazamentos

Os quatro repositórios são públicos para que qualquer pessoa possa clonar e reproduzir os passos. Por isso:

| Risco | Controle |
|---|---|
| Segredo commitado | Varredura de segredos com bloqueio de push no GitHub; `gitleaks` em todo PR sobre o histórico inteiro (job `segredos`); hook do `pre-commit` (`pre-commit install`); `.gitignore` para `*.tfvars`, `*.env`, `*.pem`, estado e planos |
| Chave do GitHub App | Variável efêmera e `value_wo`: nunca entra no plano, no estado nem no Git; só no Key Vault privado |
| IDs da assinatura, do tenant e das contas nos logs | Guardados como segredos do GitHub, que o Actions mascara em qualquer linha do log, inclusive dentro de IDs de recurso |
| Segredo impresso por um passo | Regra `sem_expressao_no_run`: nenhum `${{ }}` dentro de `run`, valores só por `env`; `sem_depuracao` proíbe `set -x`, `ACTIONS_STEP_DEBUG` e `TF_LOG`; `az_silencioso` exige `--output none` em todo `az` |
| Plano e estado nos logs | `terraform_sem_saida`: `plan` sempre com `-out` e saída redirecionada, `apply` com saída redirecionada; `sem_estado_nos_logs` proíbe `terraform show`, `output` e `state` (exceto `show -json` direto para `jq`, para resumir o plano) |
| Plano baixado por qualquer pessoa | `sem_artefato_de_estado` proíbe publicar plano ou estado como artefato; as pipelines guardam o plano em `planos/` no container do seu repositório, na storage privada, e uma política de ciclo de vida apaga planos e versões depois de 7 dias |
| Código de fork com acesso a segredos | `sem_pull_request_target`; aprovação obrigatória para workflows de qualquer contribuidor externo; PR de fork não recebe segredos nem token OIDC |
| Segredo de apply fora do portão | `segredo_so_em_environment`: só `GITHUB_TOKEN`, tenant, assinatura e a conta de plan podem ser usados fora de um environment; o resto, inclusive `azure/login` com outra conta, exige environment |
| Workflow inseguro | `zizmor` e as regras de `politicas/workflows.rego` (job `workflows`); actions só da lista permitida e fixadas por SHA; `persist-credentials: false` em todo checkout |

As regras de `politicas/workflows.rego` valem para os workflows de qualquer um dos quatro repositórios: copie o arquivo e o seu teste para a pasta `politicas/` de cada um.

## Rotação da chave do GitHub App

Gere a nova chave no GitHub, exporte `TF_VAR_github_app_chave_privada`, incremente `github_app_chave_versao` e aplique. Depois, revogue a chave antiga no GitHub.
