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

run "estado_privado" {
  command = plan

  assert {
    condition     = azurerm_storage_account.estado.public_network_access_enabled == false && azurerm_storage_account.estado.network_rules[0].default_action == "Deny"
    error_message = "Estado sem rede pública."
  }

  assert {
    condition = (
      azurerm_storage_account.estado.shared_access_key_enabled == false &&
      azurerm_storage_account.estado.default_to_oauth_authentication &&
      azurerm_storage_account.estado.allow_nested_items_to_be_public == false &&
      azurerm_storage_account.estado.min_tls_version == "TLS1_2"
    )
    error_message = "Só Entra ID, nada público, TLS 1.2."
  }

  assert {
    condition = (
      azurerm_storage_account.estado.account_replication_type == "GZRS" &&
      azurerm_storage_account.estado.blob_properties[0].versioning_enabled &&
      azurerm_storage_account.estado.blob_properties[0].delete_retention_policy[0].days == 30 &&
      azurerm_storage_account.estado.blob_properties[0].container_delete_retention_policy[0].days == 30
    )
    error_message = "GZRS, versionado e com soft delete de 30 dias."
  }

  assert {
    condition     = azurerm_management_lock.estado.lock_level == "CanNotDelete" && azurerm_management_lock.estado.scope == azurerm_storage_account.estado.id
    error_message = "Lock CanNotDelete na storage."
  }

  assert {
    condition     = azurerm_private_endpoint.privado["estado"].private_service_connection[0].subresource_names == tolist(["blob"])
    error_message = "O runner alcança o estado por private endpoint."
  }
}

run "acesso_temporario_do_administrador" {
  command = plan

  variables {
    ips_administracao = ["203.0.113.10"]
  }

  assert {
    condition = (
      azurerm_storage_account.estado.public_network_access_enabled &&
      azurerm_storage_account.estado.network_rules[0].default_action == "Deny" &&
      azurerm_storage_account.estado.network_rules[0].ip_rules == toset(["203.0.113.10"])
    )
    error_message = "Com IP de administração, só ele entra pela rede pública da storage."
  }

  assert {
    condition = (
      azurerm_key_vault.cicd.public_network_access_enabled &&
      azurerm_key_vault.cicd.network_acls[0].default_action == "Deny" &&
      azurerm_key_vault.cicd.network_acls[0].ip_rules == toset(["203.0.113.10"])
    )
    error_message = "Com IP de administração, só ele entra pela rede pública do Key Vault."
  }

  assert {
    condition = (
      azurerm_container_registry.cicd.public_network_access_enabled &&
      azurerm_container_registry.cicd.network_rule_set[0].default_action == "Deny" &&
      [for r in azurerm_container_registry.cicd.network_rule_set[0].ip_rule : r.ip_range] == ["203.0.113.10/32"]
    )
    error_message = "Com IP de administração, só ele entra pela rede pública do ACR."
  }
}

run "container_por_repositorio" {
  command = plan

  assert {
    condition     = toset([for c in azurerm_storage_container.tfstate : c.name]) == toset(["tfstate-bootstrap", "tfstate-landing-zones", "tfstate-lz-aplicacao"])
    error_message = "Um container por repositório que guarda estado."
  }

  assert {
    condition     = alltrue([for c in azurerm_storage_container.tfstate : c.container_access_type == "private"])
    error_message = "Containers privados."
  }
}

run "planos_expiram" {
  command = plan

  assert {
    condition     = azurerm_storage_management_policy.planos.storage_account_id == azurerm_storage_account.estado.id
    error_message = "Política de ciclo de vida na storage do estado."
  }

  assert {
    condition = (
      toset(azurerm_storage_management_policy.planos.rule[0].filters[0].prefix_match) == toset(["tfstate-landing-zones/planos/", "tfstate-lz-aplicacao/planos/"]) &&
      azurerm_storage_management_policy.planos.rule[0].filters[0].blob_types == toset(["blockBlob"])
    )
    error_message = "Só os planos guardados pelas pipelines, nunca o estado."
  }

  assert {
    condition = (
      azurerm_storage_management_policy.planos.rule[0].enabled &&
      azurerm_storage_management_policy.planos.rule[0].actions[0].base_blob[0].delete_after_days_since_modification_greater_than == 7 &&
      azurerm_storage_management_policy.planos.rule[0].actions[0].version[0].delete_after_days_since_creation == 7
    )
    error_message = "Planos e as suas versões apagados depois de 7 dias."
  }
}
