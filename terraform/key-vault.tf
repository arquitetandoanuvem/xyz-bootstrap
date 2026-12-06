<<<<<<< HEAD
# tflint-ignore: azurerm_resources_missing_prevent_destroy
resource "azurerm_key_vault" "cicd" {
  #checkov:skip=CKV_AZURE_189:rede pública só com ips_administracao
  #checkov:skip=CKV_AZURE_110:purge protection desligada temporariamente durante os testes, a pedido; volta com key_vault_protegido = true
  #checkov:skip=CKV_AZURE_42:recuperação limitada a 7 dias temporariamente durante os testes, a pedido; volta com key_vault_protegido = true
  name                          = "kv-xyz-cicd-brs-${local.sufixo}${var.key_vault_geracao > 1 ? format("%02d", var.key_vault_geracao) : ""}"
=======
resource "azurerm_key_vault" "cicd" {
  #checkov:skip=CKV_AZURE_189:rede pública só com ips_administracao
  name                          = "kv-xyz-cicd-brs-${local.sufixo}"
>>>>>>> 3576dde3b4799b48b80cc7bfd0b854521d070317
  location                      = azurerm_resource_group.bootstrap.location
  resource_group_name           = azurerm_resource_group.bootstrap.name
  tenant_id                     = data.azurerm_subscription.atual.tenant_id
  sku_name                      = "standard"
  rbac_authorization_enabled    = true
<<<<<<< HEAD
  purge_protection_enabled      = var.key_vault_protegido
  soft_delete_retention_days    = var.key_vault_protegido ? 90 : 7
=======
  purge_protection_enabled      = true
  soft_delete_retention_days    = 90
>>>>>>> 3576dde3b4799b48b80cc7bfd0b854521d070317
  public_network_access_enabled = local.rede_publica
  tags                          = var.tags

  network_acls {
    default_action = "Deny"
    bypass         = "AzureServices"
    ip_rules       = var.ips_administracao
  }
<<<<<<< HEAD
}

# tflint-ignore: azurerm_resources_missing_prevent_destroy
=======

  lifecycle {
    prevent_destroy = true
  }
}

>>>>>>> 3576dde3b4799b48b80cc7bfd0b854521d070317
resource "azurerm_key_vault_secret" "github_app" {
  name             = "github-app-chave-privada"
  key_vault_id     = azurerm_key_vault.cicd.id
  value_wo         = var.github_app_chave_privada
  value_wo_version = var.github_app_chave_versao
  content_type     = "application/x-pem-file"
  expiration_date  = timeadd(plantimestamp(), "8760h")

  depends_on = [azurerm_role_assignment.administrador_kv, azurerm_private_endpoint.privado]

  lifecycle {
<<<<<<< HEAD
    ignore_changes = [expiration_date]
=======
    prevent_destroy = true
    ignore_changes  = [expiration_date]
>>>>>>> 3576dde3b4799b48b80cc7bfd0b854521d070317
  }
}
