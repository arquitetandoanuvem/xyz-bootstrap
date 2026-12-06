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

run "contas_por_repositorio" {
  command = plan

  assert {
    condition = toset([for i in azurerm_user_assigned_identity.conta : i.name]) == toset([
      "id-xyz-gh-lz-plan",
      "id-xyz-gh-lz-apply",
      "id-xyz-gh-app-plan",
      "id-xyz-gh-app-apply",
      "id-xyz-gh-runner-imagem",
      "id-xyz-gh-lz-imagens",
      "id-xyz-gh-app-release",
    ])
    error_message = "Sete contas, com os nomes do contrato."
  }

  assert {
    condition = { for k, c in local.contas : k => c.repositorio } == {
      lz-plan       = "landing_zones"
      lz-apply      = "landing_zones"
      app-plan      = "lz_aplicacao"
      app-apply     = "lz_aplicacao"
      runner-imagem = "bootstrap"
      lz-imagens    = "landing_zones"
      app-release   = "aplicacao"
    }
    error_message = "Cada conta pertence ao repositório da tabela da spec."
  }
}

run "conta_de_um_so_repositorio" {
  command = plan

  assert {
    condition = alltrue([
      for c in keys(local.contas) : length(distinct([
        for k, f in azurerm_federated_identity_credential.github : split(":", f.subject)[1] if startswith(k, "${c}/")
      ])) == 1
    ])
    error_message = "As credenciais de cada conta citam um único repositório."
  }
}
