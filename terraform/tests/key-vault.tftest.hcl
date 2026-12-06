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
}

run "key_vault_privado" {
  command = plan

  assert {
    condition = (
      azurerm_key_vault.cicd.public_network_access_enabled == false &&
      azurerm_key_vault.cicd.network_acls[0].default_action == "Deny" &&
      azurerm_key_vault.cicd.purge_protection_enabled &&
      azurerm_key_vault.cicd.rbac_authorization_enabled &&
      azurerm_key_vault.cicd.soft_delete_retention_days == 90
    )
    error_message = "Key Vault sem rede pública, com RBAC e proteção contra exclusão."
  }

  assert {
    condition     = azurerm_private_endpoint.privado["kv"].private_service_connection[0].subresource_names == tolist(["vault"])
    error_message = "O runner lê a chave por private endpoint."
  }

  assert {
    condition = (
      azurerm_key_vault_secret.github_app.name == "github-app-chave-privada" &&
      azurerm_key_vault_secret.github_app.content_type == "application/x-pem-file" &&
      azurerm_key_vault_secret.github_app.expiration_date != null &&
      azurerm_key_vault_secret.github_app.value_wo_version == 1
    )
    error_message = "Chave do GitHub App com data de expiração, gravada sem passar pelo estado."
  }

  assert {
    condition = (
      azurerm_role_assignment.runner_kv.role_definition_name == "Key Vault Secrets User" &&
      azurerm_role_assignment.runner_kv.scope == azurerm_key_vault_secret.github_app.resource_versionless_id
    )
    error_message = "A identidade do runner lê só o segredo do App."
  }
}
