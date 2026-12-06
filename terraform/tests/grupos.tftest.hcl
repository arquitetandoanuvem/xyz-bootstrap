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

run "grupos_por_perfil" {
  command = plan

  assert {
    condition     = { for k, g in azuread_group.perfil : k => g.display_name } == { seguranca = "grp-xyz-seguranca", aplicacao = "grp-xyz-aplicacao", plataforma = "grp-xyz-plataforma" }
    error_message = "Três grupos, um por perfil, com os nomes do contrato."
  }

  assert {
    condition = alltrue([
      for g in azuread_group.perfil :
      g.security_enabled && g.mail_enabled == false && g.assignable_to_role == false && g.prevent_duplicate_names && g.description != ""
    ])
    error_message = "Grupos de segurança, sem e-mail, sem papel de diretório e sem nome duplicado."
  }

  assert {
    condition     = alltrue([for g in azuread_group.perfil : g.owners == toset(["22222222-2222-2222-2222-222222222222"])])
    error_message = "O administrador que aplica é o dono dos grupos."
  }

  assert {
    condition     = keys(output.grupos) == ["aplicacao", "plataforma", "seguranca"]
    error_message = "Object IDs publicados para o repositório 2."
  }
}
