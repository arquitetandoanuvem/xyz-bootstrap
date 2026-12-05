mock_data "azurerm_subscription" {
  defaults = {
    id              = "/subscriptions/00000000-0000-0000-0000-000000000000"
    subscription_id = "00000000-0000-0000-0000-000000000000"
    tenant_id       = "11111111-1111-1111-1111-111111111111"
  }
}

mock_data "azurerm_client_config" {
  defaults = {
    object_id = "22222222-2222-2222-2222-222222222222"
    tenant_id = "11111111-1111-1111-1111-111111111111"
  }
}

mock_data "azurerm_private_dns_zone" {
  defaults = {
    id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-xyz-lz-rede-brs/providers/Microsoft.Network/privateDnsZones/hub"
  }
}

mock_resource "azurerm_resource_group" {
  defaults = {
    id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-xyz-plataforma-bootstrap-brs"
  }
}

mock_resource "azurerm_user_assigned_identity" {
  defaults = {
    id           = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-xyz-plataforma-bootstrap-brs/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id"
    principal_id = "33333333-3333-3333-3333-333333333333"
    client_id    = "44444444-4444-4444-4444-444444444444"
  }
}

mock_resource "azurerm_storage_account" {
  defaults = {
    id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-xyz-plataforma-bootstrap-brs/providers/Microsoft.Storage/storageAccounts/st"
  }
}

mock_resource "azurerm_storage_container" {
  defaults = {
    id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-xyz-plataforma-bootstrap-brs/providers/Microsoft.Storage/storageAccounts/st/blobServices/default/containers/c"
  }
}

mock_resource "azurerm_virtual_network" {
  defaults = {
    id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-xyz-plataforma-bootstrap-brs/providers/Microsoft.Network/virtualNetworks/vnet"
  }
}

mock_resource "azurerm_subnet" {
  defaults = {
    id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-xyz-plataforma-bootstrap-brs/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet"
  }
}

mock_resource "azurerm_network_security_group" {
  defaults = {
    id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-xyz-plataforma-bootstrap-brs/providers/Microsoft.Network/networkSecurityGroups/nsg"
  }
}

mock_resource "azurerm_public_ip" {
  defaults = {
    id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-xyz-plataforma-bootstrap-brs/providers/Microsoft.Network/publicIPAddresses/pip"
  }
}

mock_resource "azurerm_nat_gateway" {
  defaults = {
    id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-xyz-plataforma-bootstrap-brs/providers/Microsoft.Network/natGateways/ng"
  }
}

mock_resource "azurerm_private_dns_zone" {
  defaults = {
    id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-xyz-plataforma-bootstrap-brs/providers/Microsoft.Network/privateDnsZones/provisoria"
  }
}

mock_resource "azurerm_key_vault" {
  defaults = {
    id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-xyz-plataforma-bootstrap-brs/providers/Microsoft.KeyVault/vaults/kv"
  }
}

mock_resource "azurerm_key_vault_secret" {
  defaults = {
    id                      = "https://kv.vault.azure.net/secrets/github-app-chave-privada/abc"
    versionless_id          = "https://kv.vault.azure.net/secrets/github-app-chave-privada"
    resource_versionless_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-xyz-plataforma-bootstrap-brs/providers/Microsoft.KeyVault/vaults/kv/secrets/github-app-chave-privada"
  }
}

mock_resource "azurerm_container_registry" {
  defaults = {
    id           = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-xyz-plataforma-bootstrap-brs/providers/Microsoft.ContainerRegistry/registries/acr"
    login_server = "acrxyzcicdbrs.azurecr.io"
  }
}

mock_resource "azurerm_role_definition" {
  defaults = {
    role_definition_resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000/providers/Microsoft.Authorization/roleDefinitions/55555555-5555-5555-5555-555555555555"
  }
}

mock_resource "azurerm_log_analytics_workspace" {
  defaults = {
    id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-xyz-plataforma-bootstrap-brs/providers/Microsoft.OperationalInsights/workspaces/log"
  }
}

mock_resource "azurerm_container_app_environment" {
  defaults = {
    id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-xyz-plataforma-bootstrap-brs/providers/Microsoft.App/managedEnvironments/cae"
  }
}

mock_resource "azurerm_container_app_job" {
  defaults = {
    id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-xyz-plataforma-bootstrap-brs/providers/Microsoft.App/jobs/caj"
  }
}
