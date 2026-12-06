resource "azurerm_container_registry" "cicd" {
  #checkov:skip=CKV_AZURE_164:imagem verificada pelo Trivy antes da importação
  #checkov:skip=CKV_AZURE_165:uma única região
  #checkov:skip=CKV_AZURE_166:imagem verificada pelo Trivy antes da importação
  name                          = "acrxyzcicdbrs${local.sufixo}"
  resource_group_name           = azurerm_resource_group.bootstrap.name
  location                      = azurerm_resource_group.bootstrap.location
  sku                           = "Premium"
  admin_enabled                 = false
  anonymous_pull_enabled        = false
  public_network_access_enabled = local.rede_publica
  network_rule_bypass_option    = "AzureServices"
  zone_redundancy_enabled       = true
  data_endpoint_enabled         = true
  retention_policy_in_days      = 7
  tags                          = var.tags

  network_rule_set {
    default_action = "Deny"
    ip_rule = [for ip in var.ips_administracao : {
      action   = "Allow"
      ip_range = strcontains(ip, "/") ? ip : "${ip}/32"
    }]
  }
}
