mock_provider "azurerm" {
  override_during = plan
  source          = "./tests/mocks/azurerm"
}

mock_provider "azapi" {
  override_during = plan
  source          = "./tests/mocks/azapi"
}

mock_provider "azuread" {
  override_during = plan
  source          = "./tests/mocks/azuread"
}

variables {
  subscription_id = "00000000-0000-0000-0000-000000000000"
  github_owner    = { nome = "empresa-xyz", id = 1000 }
  repositorios = {
    bootstrap     = { nome = "xyz-bootstrap", id = 101 }
    landing_zones = { nome = "xyz-landing-zones", id = 102 }
    lz_aplicacao  = { nome = "xyz-lz-aplicacao", id = 103 }
    aplicacao     = { nome = "xyz-aplicacao", id = 104 }
  }
  github_app               = { app_id = "123", installation_id = "456" }
  github_app_chave_privada = "chave-de-teste"
  ips_administracao        = []
  runner_imagem_tag        = null
  dns_no_hub               = false
  key_vault_protegido      = false
  key_vault_geracao        = 1
}

run "federacao_por_repositorio" {
  command = plan

  assert {
    condition = { for k, f in azurerm_federated_identity_credential.github : k => f.subject } == {
      "lz-plan/pull_request"              = "repo:empresa-xyz@1000/xyz-landing-zones@102:pull_request"
      "lz-plan/ref:refs/heads/main"       = "repo:empresa-xyz@1000/xyz-landing-zones@102:ref:refs/heads/main"
      "lz-apply/environment:producao"     = "repo:empresa-xyz@1000/xyz-landing-zones@102:environment:producao"
      "lz-apply/environment:destruicao"   = "repo:empresa-xyz@1000/xyz-landing-zones@102:environment:destruicao"
      "app-plan/pull_request"             = "repo:empresa-xyz@1000/xyz-lz-aplicacao@103:pull_request"
      "app-plan/ref:refs/heads/main"      = "repo:empresa-xyz@1000/xyz-lz-aplicacao@103:ref:refs/heads/main"
      "app-apply/environment:producao"    = "repo:empresa-xyz@1000/xyz-lz-aplicacao@103:environment:producao"
      "app-apply/environment:destruicao"  = "repo:empresa-xyz@1000/xyz-lz-aplicacao@103:environment:destruicao"
      "runner-imagem/environment:release" = "repo:empresa-xyz@1000/xyz-bootstrap@101:environment:release"
      "lz-imagens/environment:release"    = "repo:empresa-xyz@1000/xyz-landing-zones@102:environment:release"
      "app-release/environment:release"   = "repo:empresa-xyz@1000/xyz-aplicacao@104:environment:release"
    }
    error_message = "Subjects exatos, no formato imutável owner@id/repo@id."
  }

  assert {
    condition = alltrue([
      for f in azurerm_federated_identity_credential.github :
      f.issuer == "https://token.actions.githubusercontent.com" && f.audience == tolist(["api://AzureADTokenExchange"])
    ])
    error_message = "Emissor do GitHub Actions e audiência do Entra ID."
  }

  assert {
    condition     = alltrue([for f in azurerm_federated_identity_credential.github : can(regex("^[a-z0-9][a-z0-9_-]{2,119}$", f.name))])
    error_message = "Nomes de credencial válidos no Entra ID."
  }
}
