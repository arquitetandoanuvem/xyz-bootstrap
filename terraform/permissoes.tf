resource "azurerm_role_definition" "importar_imagens" {
  name              = "xyz-acr-importar-imagens"
  scope             = local.assinatura
  description       = "Importar imagens em um ACR."
  assignable_scopes = [local.assinatura]

  permissions {
    actions = [
      "Microsoft.ContainerRegistry/registries/read",
      "Microsoft.ContainerRegistry/registries/importImage/action",
    ]
  }
}

resource "azurerm_role_definition" "peering_hub" {
  name              = "xyz-rede-peering-hub"
  scope             = local.assinatura
  description       = "Criar e remover peerings em uma VNet."
  assignable_scopes = [local.assinatura]

  permissions {
    actions = [
      "Microsoft.Network/virtualNetworks/read",
      "Microsoft.Network/virtualNetworks/peer/action",
      "Microsoft.Network/virtualNetworks/virtualNetworkPeerings/read",
      "Microsoft.Network/virtualNetworks/virtualNetworkPeerings/write",
      "Microsoft.Network/virtualNetworks/virtualNetworkPeerings/delete",
    ]
  }
}

resource "azurerm_role_assignment" "conta" {
  for_each             = local.permissoes
  scope                = local.escopos[each.value.alvo]
  role_definition_name = contains(keys(local.papeis_customizados), each.value.papel) ? null : each.value.papel
  role_definition_id   = lookup(local.papeis_customizados, each.value.papel, null)
  principal_id         = azurerm_user_assigned_identity.conta[each.value.conta].principal_id
  principal_type       = "ServicePrincipal"
  condition            = each.value.condicao
  condition_version    = each.value.condicao == null ? null : "2.0"
}

resource "azurerm_role_assignment" "administrador_estado" {
  scope                = azurerm_storage_container.tfstate["bootstrap"].id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = data.azurerm_client_config.atual.object_id
}

resource "azurerm_role_assignment" "administrador_kv" {
  scope                = azurerm_key_vault.cicd.id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = data.azurerm_client_config.atual.object_id
}

resource "azurerm_role_assignment" "runner_acr" {
  scope                = azurerm_container_registry.cicd.id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_user_assigned_identity.runner.principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "runner_kv" {
  scope                = azurerm_key_vault_secret.github_app.resource_versionless_id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_user_assigned_identity.runner.principal_id
  principal_type       = "ServicePrincipal"
}
