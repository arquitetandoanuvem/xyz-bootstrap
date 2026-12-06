# Spec 1: `xyz-bootstrap`

Status: **aprovada em 03/12/2026 e implementada em 04/12/2026**. As diferenças entre esta spec e o código estão na seção 14.

Base: `00-premissas-e-harness.md`, `01-xyz-bootstrap.md` e `decisoes-em-aberto.md` (decisões 1 a 11). Fonte de trechos já testados: `referencia/infra/01-bootstrap`, `referencia/runner` e `referencia/.github/workflows/runner-imagem.yml`.

## 1. Problema

Antes de qualquer pipeline, alguém precisa criar as identidades que ela usa, o lugar onde o estado do Terraform fica e o runner que alcança recursos privados. Isso exige privilégio alto e acontece uma vez, aplicado por um administrador, pelo Azure Cloud Shell, com `plan -out`, revisão, `conftest` e `apply` do plano. É o único apply manual do projeto.

## 2. Pontos decididos

Decisão do Rafa em 03/12/2026: P1 a P6 aprovados como propostos (em P2, cada repositório atendido tem o seu runner); P7 decidido como "zonas padronizadas no hub, movidas para lá depois do bootstrap" (seção 12).

| # | Ponto | Proposta | Por quê |
|---|---|---|---|
| P1 | Formato do subject das credenciais federadas | **Subject imutável**: `repo:<owner>@<owner_id>/<repo>@<repo_id>:<contexto>` | O GitHub aplica esse formato a todo repositório criado depois de 15/07/2026. Os quatro repositórios serão criados agora, então o formato da referência (`repo:<owner>/<repo>:...`) seria recusado pelo Entra ID. Fontes: [changelog do GitHub](https://github.blog/changelog/2026-04-23-immutable-subject-claims-for-github-actions-oidc-tokens), [Microsoft Entra](https://learn.microsoft.com/en-us/entra/workload-id/workload-identities-github-immutable-subjects). Ganho extra: renomear ou recriar um repositório com o mesmo nome não herda a confiança |
| P2 | Runner atendendo dois repositórios | **Um Container Apps job por repositório atendido** (mesmo ambiente, mesma imagem, mesmo GitHub App), cada um com o seu scaler e o seu `GITHUB_REPOSITORIO` | O scaler `github-runner` do KEDA conta a fila de vários repositórios, mas não diz ao contêiner em qual repositório registrar ([KEDA](https://keda.sh/docs/2.20/scalers/github-runner/)). As permissões do App (Administration RW, Actions R) são de repositório, não de organização. O runner nunca atende `xyz-aplicacao` (público) |
| P3 | Identidade do runner invisível para os jobs | `identitySettings` com `lifecycle = None` na identidade do runner, por `azapi_update_resource` | Sem isso, qualquer workflow no runner obtém token da identidade do runner e lê a chave do GitHub App no Key Vault. `None` mantém a identidade só para pull no ACR, scaler e referência ao Key Vault ([Container Apps](https://learn.microsoft.com/azure/container-apps/managed-identity)). A documentação cita apps; o suporte em jobs será confirmado na referência da API antes do código, e a falta dele volta como divergência |
| P4 | Nome do RG | `rg-xyz-plataforma-bootstrap-brs` em vez de `rg-xyz-plat-bootstrap` | A spec 01 diverge da convenção `<tipo>-xyz-<lz>-<função>-brs` da seção 0.3. A tabela de nomes (seção 5) segue a convenção em tudo |
| P5 | Papel customizado de importação | Definido no escopo da assinatura, com `assignable_scopes` = assinatura | Os ACRs compartilhado e da aplicação ainda não existem; os repositórios 2 e 3 encontram o papel pelo nome e o atribuem só no seu ACR. Na referência ele estava preso ao ACR do CI/CD |
| P6 | RBAC Administrator de `id-xyz-gh-lz-apply` | Com condição: não pode atribuir nem remover Owner, User Access Administrator e Role Based Access Control Administrator | Sem condição, a conta de apply de um repositório pode se dar Owner. A condição não muda o que o repositório 2 precisa fazer (atribuir Contributor com condição, papéis customizados, papéis de dados e de leitura) |
| P7 | Zonas DNS privadas | Padronizadas no hub; provisórias no bootstrap até a etapa 2.2 (seção 12) | Afeta o repositório 2 |

Não há alteração nas premissas.

## 3. Estrutura do repositório

```
xyz-bootstrap/
├── README.md
├── specs/01-xyz-bootstrap.md
├── terraform/
│   ├── versions.tf  providers.tf  backend.tf  variables.tf  locals.tf
│   ├── main.tf               RG e registro dos resource providers
│   ├── contas.tf             UAMIs por repositório
│   ├── federacao.tf          credenciais federadas
│   ├── permissoes.tf         atribuições de papéis e papel de importação
│   ├── estado.tf             storage, containers, lock
│   ├── rede.tf               VNet, sub-redes, NSGs, NAT
│   ├── acesso-privado.tf     zonas DNS e private endpoints
│   ├── key-vault.tf
│   ├── acr.tf
│   ├── runner.tf             ambiente, jobs, identidade do runner
│   ├── outputs.tf
│   ├── backend.hcl.exemplo  terraform.tfvars.exemplo
│   └── tests/                um arquivo .tftest.hcl por grupo da seção 9
├── politicas/
│   ├── bootstrap.rego  bootstrap_test.rego  dados.json
│   └── testes/               planos JSON de exemplo para o opa test
├── runner/Dockerfile  runner/entrypoint.sh
├── .github/
│   ├── workflows/validacao.yml  workflows/runner-imagem.yml
│   ├── CODEOWNERS  dependabot.yml
├── .tflint.hcl  .checkov.yaml  .gitignore
```

Sem comentários narrativos em nenhum desses arquivos. Exceções do Checkov só com `checkov:skip=<ID>:<motivo>`.

## 4. Variáveis

| Variável | Tipo | Padrão | Uso |
|---|---|---|---|
| `subscription_id` | string | — | Assinatura única |
| `location` | string | `brazilsouth` | Validação: só `brazilsouth` |
| `github_owner` | object `{ nome, id }` | — | Dono dos repositórios, com o ID numérico |
| `repositorios` | map(object `{ nome, id }`) | chaves fixas: `bootstrap`, `landing_zones`, `lz_aplicacao`, `aplicacao` | Validação: exatamente essas chaves |
| `ips_administracao` | list(string) | `[]` | Exceção temporária de rede do administrador |
| `runner_imagem_tag` | string | `null` | Sem tag, os jobs do runner não são criados |
| `runner_rotulo` | string | `xyz-plataforma` | Rótulo dos jobs |
| `runner_repositorios` | set(string) | `["landing_zones", "lz_aplicacao"]` | Validação: subconjunto de `landing_zones` e `lz_aplicacao` |
| `github_app` | object `{ app_id, installation_id }` | — | GitHub App do runner |
| `github_app_chave_privada` | string, sensitive | — | Só por `TF_VAR_github_app_chave_privada` |
| `provedores_de_recursos` | set(string) | lista da seção 6.1 | Registro explícito |
| `dns_no_hub` | bool | `false` | `false`: zonas provisórias no RG do bootstrap. `true`: usa as zonas do hub (seção 12) |
| `tags` | map(string) | `LandingZone=plataforma`, `CostCenter=Plataforma-Cloud`, `Owner=time-plataforma`, `DataClass=Interno`, `Environment=prod`, `ManagedBy=terraform-bootstrap` | Validação: as cinco tags obrigatórias presentes |

Os IDs numéricos vêm de `gh api repos/<owner>/<repo> --jq '{id, owner: .owner.id}'` e ficam no `terraform.tfvars` do administrador (não são segredo, mas o arquivo real não vai para o Git; só o `.exemplo`).

## 5. Nomes (contrato publicado para os repositórios 2 a 4)

`<sufixo>` = os 6 primeiros caracteres de `md5(<id da assinatura>)`, calculável por qualquer repositório.

| Recurso | Nome |
|---|---|
| RG | `rg-xyz-plataforma-bootstrap-brs` |
| RG de infraestrutura do Container Apps | `rg-xyz-plataforma-bootstrap-aca-brs` |
| Contas das pipelines | `id-xyz-gh-lz-plan`, `id-xyz-gh-lz-apply`, `id-xyz-gh-app-plan`, `id-xyz-gh-app-apply`, `id-xyz-gh-runner-imagem`, `id-xyz-gh-lz-imagens`, `id-xyz-gh-app-release` |
| Identidade do runner | `id-xyz-cicd-runner-brs` |
| Papel customizado | `xyz-acr-importar-imagens` |
| Storage do estado | `stxyztfstatebrs<sufixo>` |
| Containers | `tfstate-bootstrap`, `tfstate-landing-zones`, `tfstate-lz-aplicacao` |
| VNet e sub-redes | `vnet-xyz-cicd-brs` (`10.9.0.0/24`): `snet-xyz-cicd-runner-brs` (`10.9.0.0/27`), `snet-xyz-cicd-pe-brs` (`10.9.0.32/27`) |
| NSGs | `nsg-xyz-cicd-runner-brs`, `nsg-xyz-cicd-pe-brs` |
| NAT e IP | `ng-xyz-cicd-brs`, `pip-xyz-cicd-nat-brs` |
| Zonas DNS privadas | `privatelink.blob.core.windows.net`, `privatelink.vaultcore.azure.net`, `privatelink.azurecr.io`; provisórias no RG do bootstrap, definitivas em `rg-xyz-lz-rede-brs` |
| Links da VNet de CI/CD | `link-xyz-cicd-brs` em cada zona |
| Private endpoints | `pe-xyz-cicd-estado-brs`, `pe-xyz-cicd-kv-brs`, `pe-xyz-cicd-acr-brs` |
| Key Vault | `kv-xyz-cicd-brs-<sufixo>` |
| ACR | `acrxyzcicdbrs<sufixo>` |
| Log Analytics | `log-xyz-cicd-brs` |
| Ambiente do Container Apps | `cae-xyz-cicd-brs` |
| Jobs do runner | `caj-xyz-cicd-runner-lz-brs`, `caj-xyz-cicd-runner-app-brs` |

## 6. Componentes e mudanças por arquivo

### 6.1 `main.tf`, `providers.tf`, `versions.tf`, `backend.tf`
- `hashicorp/azurerm ~> 5.16`, `Azure/azapi ~> 2.8` (só para P3), Terraform `>= 1.9`.
- Provider com `resource_provider_registrations = "none"` e `storage_use_azuread = true`.
- `azurerm_resource_provider_registration` para cada item de `provedores_de_recursos`: `Microsoft.App`, `Microsoft.ContainerRegistry`, `Microsoft.ContainerService`, `Microsoft.KubernetesConfiguration`, `Microsoft.KeyVault`, `Microsoft.Storage`, `Microsoft.Network`, `Microsoft.ManagedIdentity`, `Microsoft.OperationalInsights`, `Microsoft.Insights`, `Microsoft.AlertsManagement`, `Microsoft.DBforPostgreSQL`, `Microsoft.Cdn`, `Microsoft.Security`, `Microsoft.PolicyInsights`, `Microsoft.CostManagement`, `Microsoft.Consumption`, `Microsoft.Devices`. A lista é revista quando as specs 2 a 4 forem aprovadas; os itens da fase 2 entram por PR.
- Backend `azurerm` parcial com `use_azuread_auth = true`, container `tfstate-bootstrap`.

### 6.2 `contas.tf`, `federacao.tf`
- `local.contas`: mapa com `repositorio` e `subjects` de cada conta, conforme a tabela da spec 01.
- Uma `azurerm_federated_identity_credential` por par (conta, subject), com chave `<conta>/<contexto>`, emissor `https://token.actions.githubusercontent.com`, audiência `api://AzureADTokenExchange`, subject `repo:<owner>@<owner_id>/<repo>@<repo_id>:<contexto>`.
- Contextos: plan = `pull_request` e `ref:refs/heads/main`; apply = `environment:producao` e `environment:destruicao`; importação = `environment:release`.

### 6.3 `permissoes.tf`
| Conta | Papel | Escopo |
|---|---|---|
| `id-xyz-gh-lz-plan` | Reader | Assinatura |
| `id-xyz-gh-lz-plan` | Storage Blob Data Contributor | `tfstate-landing-zones` |
| `id-xyz-gh-lz-apply` | Contributor, Resource Policy Contributor | Assinatura |
| `id-xyz-gh-lz-apply` | Role Based Access Control Administrator, com a condição de P6 | Assinatura |
| `id-xyz-gh-lz-apply` | Storage Blob Data Contributor | `tfstate-landing-zones` |
| `id-xyz-gh-app-plan`, `id-xyz-gh-app-apply` | Storage Blob Data Contributor | `tfstate-lz-aplicacao` |
| `id-xyz-gh-runner-imagem` | `xyz-acr-importar-imagens` | ACR do CI/CD |
| `id-xyz-gh-lz-imagens`, `id-xyz-gh-app-release` | nenhum | — |
| Administrador (quem aplica) | Storage Blob Data Contributor | `tfstate-bootstrap` |
| Administrador | Key Vault Secrets Officer | Key Vault do CI/CD |
| `id-xyz-cicd-runner-brs` | AcrPull | ACR do CI/CD |
| `id-xyz-cicd-runner-brs` | Key Vault Secrets User | só o segredo da chave do GitHub App |

Papel `xyz-acr-importar-imagens`: `Microsoft.ContainerRegistry/registries/read` e `Microsoft.ContainerRegistry/registries/importImage/action`, nada mais.

### 6.4 `estado.tf`
Storage GZRS, `Standard`, TLS 1.2, `shared_access_key_enabled = false`, `allow_nested_items_to_be_public = false`, versionamento, soft delete de blobs e containers de 30 dias, `public_network_access_enabled = length(ips_administracao) > 0`, `network_rules` com `default_action = Deny` e `ip_rules = ips_administracao`, lock `CanNotDelete`. Três containers privados.

### 6.5 `rede.tf`, `acesso-privado.tf`
- VNet e sub-redes da seção 5, ambas com `default_outbound_access_enabled = false`; a do runner delegada a `Microsoft.App/environments`.
- NSG em cada sub-rede com regra que nega entrada vinda de `Internet`.
- NAT Gateway Standard com IP público estático, zonal (1, 2, 3), associado à sub-rede do runner.
- Um private endpoint para cada recurso (`blob`, `vault`, `registry`) na sub-rede de PE.
- Com `dns_no_hub = false`: as três zonas no RG do bootstrap, ligadas à VNet de CI/CD, e os `private_dns_zone_group` dos endpoints apontando para elas.
- Com `dns_no_hub = true`: nenhuma zona no RG do bootstrap; as zonas são lidas por `data "azurerm_private_dns_zone"` em `rg-xyz-lz-rede-brs`; o bootstrap cria nelas o link `link-xyz-cicd-brs` da VNet de CI/CD e aponta os `private_dns_zone_group` para elas.
- O link é um único recurso por zona, cujo RG muda conforme `dns_no_hub`. A troca força substituição, e o padrão do Terraform (apagar antes de criar) garante que a VNet nunca fica ligada a duas zonas com o mesmo nome.

### 6.6 `key-vault.tf`
Standard, RBAC, purge protection, soft delete de 90 dias, rede pública só com `ips_administracao`, `network_acls` em Deny. Segredo `github-app-chave-privada`, `content_type = application/x-pem-file`, expiração em 1 ano a partir do primeiro apply.

### 6.7 `acr.tf`
Premium, `admin_enabled = false`, `anonymous_pull_enabled = false`, rede pública só com `ips_administracao`, `network_rule_bypass_option = AzureServices` (exigido para `az acr import` em registro com rede restrita, [documentação](https://learn.microsoft.com/azure/container-registry/container-registry-import-images)), redundante entre zonas, `data_endpoint_enabled`, retenção de 7 dias.

### 6.8 `runner.tf`
- Log Analytics `PerGB2018`, retenção 30 dias, cota diária 0,5 GB. Não estava na spec 01: o ambiente do Container Apps precisa de um destino de logs, e o workspace central só nasce no repositório 2.
- Ambiente do Container Apps com workload profile Consumption, VNet integrada na sub-rede do runner, load balancer interno, `public_network_access = Disabled`.
- Um `azurerm_container_app_job` por item de `runner_repositorios`, criado só quando `runner_imagem_tag` não é nulo: imagem `<acr>/xyz-github-runner:<tag>`, 2 vCPU e 4 GiB, `replica_timeout = 5400`, sem retry, gatilho por evento com regra `github-runner` (`owner`, `repos` = um repositório, `runnerScope = repo`, `labels`, `applicationID`, `installationID`, `targetWorkflowQueueLength = 1`, autenticação pela chave do App), segredo vindo do Key Vault pela identidade do runner, pull pelo ACR com a mesma identidade.
- `azapi_update_resource` em cada job com `identitySettings = [{ identity = <id do runner>, lifecycle = "None" }]` (P3).

### 6.9 `outputs.tf`
- `variaveis_github`: mapa por repositório com o que vira Variable no GitHub. `landing_zones`: `AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID`, `AZURE_CLIENT_ID_PLAN`, `AZURE_CLIENT_ID_APPLY`, `AZURE_CLIENT_ID_IMAGENS`. `lz_aplicacao`: tenant, assinatura, `PLAN`, `APPLY`. `aplicacao`: tenant, assinatura, `IMAGENS`. `bootstrap`: tenant, assinatura, `IMAGENS`, `ACR_CICD`.
- `backend_hcl`: mapa por repositório com o conteúdo do `backend.hcl` (RG, storage, container, `use_azuread_auth = true`).
- `runner`: rótulo, IP de saída, login server do ACR, nomes dos jobs.

### 6.10 `runner/`
- `Dockerfile` sobre `ghcr.io/actions/actions-runner:<versão>@sha256:<digest>`, com Azure CLI do repositório oficial da Microsoft; Dependabot atualiza versão e digest.
- `entrypoint.sh`: gera o JWT do App, pede o token da instalação, gera o JIT config para `GITHUB_REPOSITORIO` (grupo padrão do repositório, `runner_group_id = 1`, exigido pela API), apaga chave e tokens do ambiente e faz `exec ./run.sh --jitconfig`.

### 6.11 Workflows
- `validacao.yml` (PR e push na main, runner hospedado pelo GitHub, sem login na Azure, `permissions: contents: read`): `terraform fmt -check -recursive`, `init -backend=false`, `validate`, `tflint`, `terraform test`, Checkov, `opa test politicas/`, `shellcheck` no entrypoint, `hadolint` no Dockerfile.
- `runner-imagem.yml` (push na main em `runner/**`, semanal e manual; environment `release`; `permissions: contents read, id-token write, packages write`): build com tag `<versão>-<sha curto>`, Trivy (CRITICAL bloqueia), push no GHCR, `azure/login` com `AZURE_CLIENT_ID_IMAGENS` do próprio repositório, `az acr import` sem `--force`, tag no resumo do job.
- Todas as actions fixadas por SHA de commit; Dependabot para `github-actions`, `docker` e `terraform`.

## 7. Ordem do primeiro uso

1. Os grupos `grp-xyz-seguranca`, `grp-xyz-aplicacao` e `grp-xyz-plataforma` são criados pelo próprio apply (passo 4); os object IDs saem em `terraform output grupos`.
2. Criar e proteger os quatro repositórios com `scripts/criar-repositorios.sh` (`xyz-aplicacao` público; os outros privados), que imprime owner e IDs para o `terraform.tfvars`.
3. Criar o GitHub App do runner (Administration RW, Actions R) e instalá-lo só em `xyz-landing-zones` e `xyz-lz-aplicacao`.
4. No Cloud Shell: `ips_administracao = [<IP atual da sessão>]`, `export TF_VAR_github_app_chave_privada=...`, primeiro apply com estado local (`terraform init -backend=false`), `plan -out etapa1.plan`, `terraform show -json etapa1.plan > plano.json`, `conftest test plano.json -p politicas/`, `apply etapa1.plan`.
5. `terraform init -migrate-state -backend-config=backend.hcl` para levar o estado ao `tfstate-bootstrap`; apagar o estado local.
6. Rodar `runner-imagem`; informar `runner_imagem_tag`; aplicar de novo (plan, conftest, apply); voltar `ips_administracao = []` e aplicar mais uma vez.
7. Cadastrar as saídas como Variables (não Secrets) e criar os environments: `producao` (revisor obrigatório, só a main), `release` (só a main), `destruicao` (só a main, revisor obrigatório). Proteção da main com PR, revisão e checks obrigatórios.

Toda execução posterior do administrador repete o passo 4 com o IP da sessão e termina com `ips_administracao = []`.

Depois da etapa 2.2 do repositório 2 (zonas criadas no hub), o administrador aplica o bootstrap com `dns_no_hub = true`, numa janela sem pipelines rodando (seção 12).

## 8. Critérios de aceite

| ID | Critério | Verificação |
|---|---|---|
| B-A1 | **Dado** o bootstrap aplicado, **quando** um PR abre em `xyz-landing-zones`, **então** o plan autentica com `id-xyz-gh-lz-plan` sem segredo e não consegue escrever na assinatura | `plan_so_le`; depois do apply, `az group create` com a conta falha com `AuthorizationFailed` |
| B-A2 | **Dado** um token de `xyz-lz-aplicacao`, **quando** ele tenta usar uma conta de `xyz-landing-zones`, **então** o Entra ID recusa | `federacao_por_repositorio`, `conta_de_um_so_repositorio`; depois, `azure/login` com o client ID errado falha com `AADSTS700213` |
| B-A3 | **Dado** a storage do estado, **quando** alguém tenta acessá-la pela internet sem `ips_administracao`, **então** a conexão é recusada; o runner acessa pelo private endpoint | `estado_privado`; depois, `az storage blob list --auth-mode login` de fora falha, e o `terraform init` no runner funciona |
| B-A4 | **Dado** um job na fila com o rótulo do runner, **quando** o GitHub o publica, **então** um contêiner sobe, roda um único job e é descartado | `runner_por_repositorio`; depois, um workflow de teste em cada repositório atendido e a lista de execuções do job |
| B-A5 | **Dado** o ACR do runner, **quando** alguém tenta `docker push`, **então** falha; a imagem só entra por importação | `acr_privado`, `imagem_so_por_importacao`; depois, `docker push` falha |
| B-A6 | **Dado** o Checkov, **quando** roda no repositório, **então** não há falhas além das exceções aprovadas | Job do `validacao.yml` |
| B-A7 | **Dado** um token do environment `release` de `xyz-aplicacao`, **quando** ele tenta usar `id-xyz-gh-runner-imagem` ou `id-xyz-gh-lz-imagens`, **então** o Entra ID recusa | `federacao_por_repositorio`, `importacao_so_importa` |
| B-A8 | **Dado** um workflow rodando no runner, **quando** ele pede token da identidade do runner, **então** não recebe | `identidade_do_runner_fora_dos_jobs`; depois, `curl $IDENTITY_ENDPOINT` num job de teste falha |
| B-A9 | **Dado** `id-xyz-gh-lz-apply`, **quando** tenta atribuir Owner a alguém, **então** o Azure nega | `rbac_do_apply_com_condicao` |

| B-A10 | **Dado** o bootstrap aplicado com `dns_no_hub = true`, **quando** o runner resolve o nome da storage do estado, do Key Vault e do ACR, **então** recebe o IP privado a partir das zonas do hub, e o RG do bootstrap não tem nenhuma zona DNS | `dns_no_hub`; depois, `nslookup` num job de teste e `az network private-dns zone list -g rg-xyz-plataforma-bootstrap-brs` vazio |

B-A8, B-A9 e B-A10 são novos e dependem de P3, P6 e P7.

## 9. Testes a escrever antes (`terraform test`, provedores simulados)

Todos com `command = plan` e `mock_provider` para `azurerm` e `azapi`. Escritos antes do Terraform e vistos falhando.

| Arquivo | Run | Verifica |
|---|---|---|
| `contas.tftest.hcl` | `contas_por_repositorio` | Exatamente as 7 contas, com os nomes da seção 5 |
| | `conta_de_um_so_repositorio` | Os subjects de cada conta citam um único `owner@id/repo@id` |
| `federacao.tftest.hcl` | `federacao_por_repositorio` | Mapa exato chave → subject no formato imutável; emissor e audiência |
| `permissoes.tftest.hcl` | `plan_so_le` | Contas de plan só com Reader e Blob Data Contributor no próprio container |
| | `escopo_por_repositorio` | Nenhum papel de uma conta no container ou ACR de outro repositório |
| | `importacao_so_importa` | Contas de importação sem papel, exceto `runner-imagem` com `xyz-acr-importar-imagens` no ACR do CI/CD |
| | `papel_de_importacao_unico` | Papel com as duas ações, escopo e `assignable_scopes` na assinatura |
| | `papel_de_peering_unico` | Papel `xyz-rede-peering-hub` só com leitura da VNet e peering, atribuível na assinatura |
| | `rbac_do_apply_com_condicao` | Condição presente e citando os três papéis privilegiados (P6) |
| | `administrador_so_no_estado_do_bootstrap` | O administrador tem papel de dados só em `tfstate-bootstrap` |
| `estado.tftest.hcl` | `estado_privado` | Rede pública desligada, Deny, sem chave compartilhada, GZRS, versionado, retenções, lock, PE `blob` |
| | `acesso_temporario_do_administrador` | Com um IP, rede pública só para ele; os três recursos mudam juntos |
| | `container_por_repositorio` | Exatamente os três containers, privados |
| | `planos_expiram` | Política de ciclo de vida que apaga, depois de 7 dias, só os blobs em `tfstate-landing-zones/planos/` e `tfstate-lz-aplicacao/planos/` e as suas versões |
| `rede.tftest.hcl` | `runner_sem_entrada_e_com_saida_fixa` | NSGs negando a internet, sem default outbound, NAT na sub-rede do runner, ambiente interno sem rede pública |
| | `dns_provisorio_no_bootstrap` | Com `dns_no_hub = false`: três zonas no RG do bootstrap, ligadas à VNet de CI/CD, e os três endpoints apontando para elas |
| | `dns_no_hub` | Com `dns_no_hub = true`: nenhuma zona no bootstrap, três links da VNet de CI/CD nas zonas de `rg-xyz-lz-rede-brs` e os endpoints apontando para elas |
| `key-vault.tftest.hcl` | `key_vault_privado` | RBAC, purge protection, sem rede pública, PE `vault`, segredo com expiração |
| `acr.tftest.hcl` | `acr_privado` | Sem admin, sem pull anônimo, sem rede pública, redundante, retenção 7, PE `registry` |
| | `imagem_so_por_importacao` | Bypass de serviços confiáveis e nenhum papel de push para ninguém |
| `runner.tftest.hcl` | `runner_antes_da_imagem` | Sem tag, nenhum job |
| | `runner_por_repositorio` | Com tag, um job por repositório atendido, cada scaler com um só repositório, imagem do ACR do CI/CD |
| | `runner_nunca_no_repositorio_publico` | `runner_repositorios` com `aplicacao` falha na validação (`expect_failures`) |
| | `identidade_do_runner_fora_dos_jobs` | `identitySettings` com `lifecycle = None` em cada job (P3) |
| `governanca.tftest.hcl` | `nomes_e_tags` | Nomes da seção 5, cinco tags obrigatórias em todo recurso que aceita tags, só `brazilsouth` |
| | `provedores_registrados` | Um registro por item da lista |
| | `saidas_por_repositorio` | Chaves de `variaveis_github` e `backend_hcl` por repositório, com o container certo |
| `grupos.tftest.hcl` | `grupos_por_perfil` | Três grupos de segurança `grp-xyz-<perfil>`, sem e-mail, sem papel de diretório, sem nome duplicado, com o administrador como dono; object IDs publicados em `grupos` |

São 28 testes. Os 14 da spec 01 estão todos na tabela; os outros 14 cobrem P1 a P7, o papel de peering, os grupos, a expiração dos planos e o contrato de nomes.

## 10. OPA

Regras em `politicas/bootstrap.rego`, sobre `terraform show -json`. `dados.json` lista as contas, o repositório de cada uma e os papéis permitidos. As credenciais e atribuições são ligadas à conta pela chave do `for_each`, porque os IDs só existem depois do apply.

| Regra | Nega quando |
|---|---|
| `plan_sem_escrita` | Uma conta `*-plan` recebe papel diferente de Reader, ou Blob Data Contributor fora de `tfstate-<seu repositório>` |
| `conta_de_um_so_repositorio` | As credenciais de uma conta citam mais de um `owner@id/repo@id`, ou um repositório diferente do de `dados.json` |
| `importacao_so_importa` | Uma conta de importação recebe papel diferente de `xyz-acr-importar-imagens`, ou o papel ganha outra ação |
| `rede_publica_desligada` | Storage, Key Vault ou ACR com rede pública ligada quando `ips_administracao` está vazia |
| `regiao_permitida` | Recurso com `location` fora de `brazilsouth` e `global` |
| `sem_papel_privilegiado` | Atribuição de Owner ou User Access Administrator a qualquer principal |

`bootstrap_test.rego` tem um caso que passa e um que falha para cada regra, com os planos de `politicas/testes/`. No CI roda `opa test politicas/`; antes de cada apply, o administrador roda `conftest test plano.json -p politicas/`.

## 11. Checkov

Exceções já aprovadas no desenho anterior, que voltam com o motivo: `CKV_AZURE_33` (conta sem filas), `CKV2_AZURE_1` (chave gerenciada pela Microsoft), `CKV2_AZURE_21` (logs do blob vão ao workspace central na LZ de segurança), `CKV_AZURE_189` (rede pública do Key Vault só com `ips_administracao`), `CKV_AZURE_164` e `CKV_AZURE_166` (Trivy antes da importação), `CKV_AZURE_165` (uma região). Qualquer falha nova no Container Apps, nos jobs ou na rede volta para aprovação antes de virar `checkov:skip`.

## 12. Decisão 12: zonas DNS privadas padronizadas no hub

**Decidido em 03/12/2026:** as zonas `privatelink.*` do projeto ficam no hub (`rg-xyz-lz-rede-brs`, repositório 2). O bootstrap cria zonas provisórias só para o período antes do hub e passa para as do hub depois da etapa 2.2.

Restrição que define o desenho: uma VNet não pode ser ligada a duas zonas com o mesmo nome, e o runner precisa resolver o estado em todo momento, inclusive durante a própria pipeline do repositório 2.

**Como a passagem acontece (troca por recriação, sem mover recurso):**

1. Bootstrap com `dns_no_hub = false`: zonas provisórias no RG do bootstrap, ligadas só à VNet de CI/CD.
2. Repositório 2, etapa 2.2: cria as zonas definitivas em `rg-xyz-lz-rede-brs`, ligadas ao hub. Não liga a VNet de CI/CD (ainda presa às provisórias) e não cria registros para os endpoints do bootstrap.
3. Administrador, numa janela sem pipelines: bootstrap com `dns_no_hub = true`. No mesmo apply, o Terraform apaga os links e as zonas provisórias, cria `link-xyz-cicd-brs` nas zonas do hub e reaponta os `private_dns_zone_group` dos três endpoints; o Azure recria os registros A nas zonas do hub. O administrador usa `ips_administracao` nesse apply, porque o próprio estado fica sem resolução por alguns segundos.
4. A partir daí, as zonas `privatelink.*` existem só no hub. Zonas que surgem depois (AKS, PostgreSQL) já nascem no hub, e o repositório 2 as liga também à VNet de CI/CD.

**Por que recriar em vez de mover:** mover a zona (`az resource move`) muda o ID dela, o que quebra os `private_dns_zone_group` do bootstrap e exige `import` no repositório 2 e `removed` aqui, com passos manuais nos dois estados. Na recriação, cada lado continua dono só do que é seu, e os registros dos endpoints são refeitos pelo próprio Azure.

**Contrato com o repositório 2:** os três links `link-xyz-cicd-brs` ficam nas zonas do hub, mas pertencem ao estado do bootstrap; o repositório 2 não os cria nem os remove, e a policy do RG de rede precisa permitir esse recurso. A spec 02 registra isso.

Opções descartadas: zonas do bootstrap como únicas do projeto (contra a padronização no hub) e zonas separadas com DNS Private Resolver (custo e peças a mais na fase 1).

## 13. Custo (a confirmar na calculadora para Brazil South)

| Recurso | Custo | Fonte |
|---|---|---|
| NAT Gateway | ~US$ 0,045/h + dados | [NAT Gateway](https://azure.microsoft.com/pricing/details/azure-nat-gateway/) |
| IP público estático Standard | ~US$ 0,005/h | [IP público](https://azure.microsoft.com/pricing/details/ip-addresses/) |
| ACR Premium | ~US$ 1,67/dia (~US$ 0,07/h) | [Container Registry](https://azure.microsoft.com/pricing/details/container-registry/) |
| 3 private endpoints | ~US$ 0,01/h cada | [Private Link](https://azure.microsoft.com/pricing/details/private-link/) |
| 3 zonas DNS privadas | ~US$ 0,50/mês cada | [Azure DNS](https://azure.microsoft.com/pricing/details/dns/) |
| Container Apps jobs | por execução; cota gratuita mensal de vCPU-s e GiB-s | [Container Apps](https://azure.microsoft.com/pricing/details/container-apps/) |
| Key Vault, storage GZRS, Log Analytics (cota 0,5 GB/dia) | centavos | páginas de preço de cada serviço |

Total fixo de ~US$ 0,15/h. Numa live de 3,5 h, ~US$ 0,55 dos US$ 10. Ligado o mês todo entre as lives, ~US$ 110/mês, quase tudo ACR Premium e NAT. Os valores são referências em US$ da tabela pública; a API de preços não foi alcançada a partir do ambiente onde esta spec foi escrita.

## 14. Divergências registradas

- RG `rg-xyz-plat-bootstrap` da spec 01 → `rg-xyz-plataforma-bootstrap-brs` (P4).
- Papel de importação passa do escopo do ACR para o da assinatura (P5).
- Log Analytics próprio do CI/CD, ausente da spec 01 (6.8).
- Quando o repositório 2 colocar a UDR para o firewall na sub-rede do runner, a saída passa a ser o firewall e o NAT deixa de ser usado; o NAT fica para o período antes do hub e pode sair por PR depois.
- O bootstrap não gerencia rota nem peering na VNet de CI/CD; esses recursos são do repositório 2 e não geram drift aqui.
- Os links da VNet de CI/CD nas zonas do hub ficam no RG de rede, mas pertencem ao estado do bootstrap (seção 12).

### Diferenças da implementação (04/12/2026)

- **Papel customizado de peering definido aqui** (`xyz-rede-peering-hub`, assinatura). Contributor não cria definições de papel (`Microsoft.Authorization/*/Write` está em NotActions) e o RBAC Administrator só atribui. Dar a `id-xyz-gh-lz-apply` o direito de criar papéis anularia a condição de P6, porque ele poderia criar um papel equivalente a Owner. O repositório 2 encontra o papel pelo nome e o atribui a `id-xyz-gh-app-apply` na VNet do hub. Teste `papel_de_peering_unico`.
- **Chave do GitHub App fora do estado**: `value_wo` e variável efêmera; a rotação é por `github_app_chave_versao`. Exige Terraform 1.11 ou mais novo.
- **Registro dos resource providers por `azapi_resource_action`** (`register`), idempotente; o recurso `azurerm_resource_provider_registration` falha quando o provedor já está registrado.
- **`prevent_destroy`** na storage, nos containers, no Key Vault e no segredo, exigido pelo tflint (`azurerm_resources_missing_prevent_destroy`).
- **`HEALTHCHECK NONE`** na imagem do runner (CKV_DOCKER_2): o contêiner roda um único job e é descartado; o Container Apps não usa HEALTHCHECK do Docker. Não é um `checkov:skip`.
- **hadolint DL3008 ignorado** em `.hadolint.yaml`: os pacotes vêm do repositório do Ubuntu e da Microsoft sem versão fixa; a imagem é reconstruída toda semana e passa pelo Trivy.
- **Planos de exemplo do `opa test` dentro de `bootstrap_test.rego`** em vez de `politicas/testes/`, e as tabelas de contas e papéis dentro de `bootstrap.rego` em vez de `dados.json`, para que `conftest test plano.json -p politicas/` funcione sem parâmetros extras. Mais uma regra além das seis: `rbac_com_condicao`.
- **Trivy fixado** em `aquasecurity/trivy-action` v0.36.0 por SHA e binário v0.77.0, posteriores ao incidente de cadeia de suprimentos de março de 2026 ([GHSA-69fq-xp46-6x23](https://github.com/aquasecurity/trivy/security/advisories/GHSA-69fq-xp46-6x23)).
- **Primeiro apply com estado local** por `backend_override.tf` (ignorado pelo Git), migrado depois para `tfstate-bootstrap`.
- **Imagem do runner fixada** em `ghcr.io/actions/actions-runner:2.338.2` por digest; a tag publicada é `<versão>-<AAAAMMDD>-<sha curto>`, para que a reconstrução semanal não sobrescreva uma tag existente.

### Mudanças pedidas em 04/12/2026

- **Decisão 4 alterada: grupos do Entra ID criados pelo bootstrap** (`grupos.tf`, provider `hashicorp/azuread ~> 3.10`), não mais à mão. O administrador precisa também do papel Groups Administrator. Os membros continuam fora do Terraform. A saída `grupos` publica os object IDs para o repositório 2. Teste `grupos_por_perfil`.
- **Script `scripts/criar-repositorios.sh`** para criar e proteger os quatro repositórios com o `gh`, com o teste `scripts/testes/criar-repositorios.test.sh` (26 verificações contra um `gh` simulado, vistas falhando antes do script) e o job `scripts` no `validacao`, que passa a ser check obrigatório da main do `xyz-bootstrap`. O script configura o GitHub, não a Azure, então não contraria a premissa de não usar scripts de provisionamento da infraestrutura.
- **Limitação de plano do GitHub:** revisor obrigatório em environment de repositório privado só existe no GitHub Enterprise ([documentação](https://docs.github.com/actions/reference/deployments-and-environments)). Sem ele, o script cria `producao` e `destruicao` só com a política de branch main, avisa e termina com código 3. Isso afeta a aprovação em `producao` dos repositórios 2 e 3 e precisa de uma decisão antes da spec 02.

### Repositórios públicos e controles contra vazamento (04/12/2026)

- **Decisão: os quatro repositórios são públicos**, para que os alunos possam clonar e reproduzir os passos. Isso resolve a limitação do revisor obrigatório em environment (gratuito em repositório público). O script cria todos públicos e para com erro se a varredura de segredos ou o revisor não puderem ser ligados.
- **IDs como segredos do GitHub, não Variables** (muda a seção 6.9 e o passo 7): o Actions mascara segredos em qualquer linha do log, inclusive dentro de IDs de recurso. A saída passa a se chamar `segredos_github`. Tenant, assinatura e a conta de plan ficam como segredos do repositório, porque o plan dos PRs não roda em environment (o subject federado é `pull_request`); as contas de apply e de importação ficam só nos environments.
- **Planos fora do GitHub:** as pipelines dos repositórios 2 e 3 guardam o plano em `planos/` no container do seu repositório e não o publicam como artefato. A storage ganha uma política de ciclo de vida que apaga planos e versões depois de 7 dias (`azurerm_storage_management_policy.planos`, teste `planos_expiram`). O PR recebe só o resumo do plano (contagem por ação e endereços), gerado por `terraform show -json | jq`.
- **Regras OPA para workflows** em `politicas/workflows.rego` (namespace `workflows`, 31 testes Rego, reaproveitáveis nos quatro repositórios): `permissoes_explicitas`, `checkout_sem_credenciais`, `sem_expressao_no_run`, `sem_depuracao`, `az_silencioso`, `sem_estado_nos_logs`, `terraform_sem_saida`, `sem_artefato_de_estado`, `sem_pull_request_target`, `segredo_so_em_environment` e `runner_proprio_so_do_repositorio` (job no runner próprio disparado por PR só roda se o PR vier do próprio repositório).
- **Novos checks obrigatórios no `validacao`:** `segredos` (gitleaks 8.30.1 sobre o histórico inteiro, binário verificado por SHA-256, com `.gitleaks.toml` que libera só os IDs públicos dos três papéis privilegiados, e o teste `scripts/testes/segredos.test.sh`) e `workflows` (conftest com as regras acima e zizmor 1.33.1 instalado com hash).
- **Hook do `pre-commit`** com o gitleaks, para os alunos barrarem um segredo antes do commit.
- **Só membros do projeto contribuem:** o script restringe a criação de PR a colaboradores (`pull_request_creation_policy = collaborators_only`, API 2026-03-10) e limita issues, comentários e PRs a colaboradores (`interaction-limits`, 6 meses, renovado a cada execução). Num repositório público, ninguém de fora tem push; com isso, também não consegue propor commits por PR. O clone e o fork continuam possíveis, porque o GitHub não permite desligar o fork em repositório público.
- **Bypass do dono para a revisão:** a proteção da main passa a ter duas regras. `protecao-main` não tem bypass (exclusão, force push, histórico linear, PR obrigatório, conversas resolvidas, squash e os checks). `revisao-main` exige as aprovações, a revisão do CODEOWNERS e uma nova aprovação depois do último push, com bypass para o papel admin do repositório (`RepositoryRole` 5) em modo `pull_request`: o dono faz o merge do próprio PR sem revisor, nunca por push direto, e os checks continuam obrigatórios. Separar em duas regras é necessário porque o bypass vale para todas as regras de um mesmo ruleset.
- **Proteção do Key Vault desligada temporariamente (05/12/2026), a pedido, até o fim dos testes:** `key_vault_protegido` (padrão `false`) controla purge protection e retenção (7 dias desligada, 90 ligada). O `prevent_destroy` do vault e do segredo saiu (o Terraform não aceita variável em `lifecycle`), com `tflint-ignore` para a regra `azurerm_resources_missing_prevent_destroy` e as exceções do Checkov `CKV_AZURE_110` e `CKV_AZURE_42`, todas marcadas como temporárias. `key_vault_geracao` muda o nome do vault quando o anterior está em soft delete com purge protection. Testes `key_vault_privado` (ajustado), `key_vault_protegido` e `key_vault_nova_geracao`. **Ao reativar:** padrão `true`, `prevent_destroy` de volta no vault e no segredo, remoção das duas exceções do Checkov e dos dois `tflint-ignore`, e o teste `key_vault_privado` volta a exigir a proteção.


### azurerm 5.x (06/12/2026)

- **Provider atualizado para `hashicorp/azurerm ~> 5.16`** (5.16.0 no lock, com hashes de todas as plataformas). No 5.0, `azurerm_private_dns_zone_virtual_network_link` trocou `resource_group_name` e `private_dns_zone_name` por `private_dns_zone_id`, e `azurerm_federated_identity_credential` não aceita mais `resource_group_name`. O link passa a usar `local.zona_id`, que já aponta para a zona provisória ou para a do hub conforme `dns_no_hub`. Os testes `rede` e `dns_no_hub` agora conferem `private_dns_zone_id` (vistos falhando antes da correção). O 5.0 também mudou o padrão de `resource_provider_registrations` para `none`, que o bootstrap já usava.
- **Aviso de `public_network_access_enabled` na storage mantido (decisão de 06/12/2026):** o argumento continua válido em toda a linha 5.x. O Checkov 3.4.14 só confere o `CKV_AZURE_59` por ele, e a regra OPA `rede_publica_desligada` também o usa. A troca por `public_network_access` fica para a migração ao azurerm 6.0.
- **Imagem do runner sem npm (06/12/2026):** a imagem base `actions-runner` 2.338.2, a mais recente, traz o npm junto do Node em `externals/`, com `cross-spawn` 7.0.3 e `tar` 6.2.1 marcados como críticos pelo Trivy. O runner só usa o binário `node` para executar actions JavaScript, então o Dockerfile remove `lib/node_modules`, `npm`, `npx` e `corepack` dessas pastas.
- **Testes independentes do ambiente (06/12/2026):** os arquivos de teste fixam `ips_administracao`, `runner_imagem_tag`, `dns_no_hub`, `key_vault_protegido` e `key_vault_geracao`. Assim um `TF_VAR_*` exportado ou um `terraform.tfvars` local não muda o resultado do `terraform test`.
