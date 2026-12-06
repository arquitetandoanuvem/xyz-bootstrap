resource "azurerm_key_vault" "cicd" {
  #checkov:skip=CKV_AZURE_189:rede pública só com ips_administracao
  name                          = "kv-xyz-cicd-brs-${local.sufixo}"
  location                      = azurerm_resource_group.bootstrap.location
  resource_group_name           = azurerm_resource_group.bootstrap.name
  tenant_id                     = data.azurerm_subscription.atual.tenant_id
  sku_name                      = "standard"
  rbac_authorization_enabled    = true
  purge_protection_enabled      = true
  soft_delete_retention_days    = 90
  public_network_access_enabled = local.rede_publica
  tags                          = var.tags

  network_acls {
    default_action = "Deny"
    bypass         = "AzureServices"
    ip_rules       = var.ips_administracao
  }

  lifecycle {
    prevent_destroy = true
  }
}

resource "azurerm_key_vault_secret" "github_app" {
  name             = "github-app-chave-privada"
  key_vault_id     = azurerm_key_vault.cicd.id
  value_wo         = var.github_app_chave_privada
  value_wo_version = var.github_app_chave_versao
  content_type     = "application/x-pem-file"
  expiration_date  = timeadd(plantimestamp(), "8760h")

  depends_on = [azurerm_role_assignment.administrador_kv, azurerm_private_endpoint.privado]

  lifecycle {
    prevent_destroy = true
    ignore_changes  = [expiration_date]
  }
}
