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

run "acr_privado" {
  command = plan

  assert {
    condition     = azurerm_container_registry.cicd.admin_enabled == false && azurerm_container_registry.cicd.anonymous_pull_enabled == false
    error_message = "ACR sem admin e sem pull anônimo."
  }

  assert {
    condition = (
      azurerm_container_registry.cicd.sku == "Premium" &&
      azurerm_container_registry.cicd.public_network_access_enabled == false &&
      azurerm_container_registry.cicd.zone_redundancy_enabled &&
      azurerm_container_registry.cicd.retention_policy_in_days == 7
    )
    error_message = "Premium, sem rede pública, redundante entre zonas, retenção de 7 dias."
  }

  assert {
    condition     = azurerm_private_endpoint.privado["acr"].private_service_connection[0].subresource_names == tolist(["registry"])
    error_message = "O runner baixa a imagem por private endpoint."
  }
}

run "imagem_so_por_importacao" {
  command = plan

  assert {
    condition     = azurerm_container_registry.cicd.network_rule_bypass_option == "AzureServices"
    error_message = "Importação aceita com a rede restrita."
  }

  assert {
    condition = alltrue([
      for p in concat([for x in local.permissoes : x.papel], [azurerm_role_assignment.runner_acr.role_definition_name]) :
      !contains(["AcrPush", "Owner", "Container Registry Repository Writer"], p)
    ])
    error_message = "Ninguém recebe papel de push."
  }

  assert {
    condition     = azurerm_role_assignment.runner_acr.role_definition_name == "AcrPull" && azurerm_role_assignment.runner_acr.scope == azurerm_container_registry.cicd.id
    error_message = "O runner só baixa imagens."
  }
}
