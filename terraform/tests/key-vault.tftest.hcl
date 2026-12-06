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
<<<<<<< HEAD
      azurerm_key_vault.cicd.rbac_authorization_enabled
    )
    error_message = "Key Vault sem rede pública e com RBAC."
  }

  assert {
    condition     = azurerm_key_vault.cicd.purge_protection_enabled == false && azurerm_key_vault.cicd.soft_delete_retention_days == 7
    error_message = "Durante os testes, sem purge protection e com retenção mínima, para o destroy liberar o nome."
=======
      azurerm_key_vault.cicd.purge_protection_enabled &&
      azurerm_key_vault.cicd.rbac_authorization_enabled &&
      azurerm_key_vault.cicd.soft_delete_retention_days == 90
    )
    error_message = "Key Vault sem rede pública, com RBAC e proteção contra exclusão."
>>>>>>> 3576dde3b4799b48b80cc7bfd0b854521d070317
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
<<<<<<< HEAD

run "key_vault_protegido" {
  command = plan

  variables {
    key_vault_protegido = true
  }

  assert {
    condition     = azurerm_key_vault.cicd.purge_protection_enabled && azurerm_key_vault.cicd.soft_delete_retention_days == 90
    error_message = "Protegido: purge protection e retenção de 90 dias."
  }
}

run "key_vault_nova_geracao" {
  command = plan

  variables {
    key_vault_geracao = 2
  }

  assert {
    condition     = azurerm_key_vault.cicd.name == "kv-xyz-cicd-brs-${substr(md5("00000000-0000-0000-0000-000000000000"), 0, 6)}02"
    error_message = "Nova geração do Key Vault com nome novo, para não colidir com um vault em soft delete."
  }
}

=======
>>>>>>> 3576dde3b4799b48b80cc7bfd0b854521d070317
