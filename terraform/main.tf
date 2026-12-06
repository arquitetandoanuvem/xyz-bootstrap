data "azurerm_subscription" "atual" {}

data "azurerm_client_config" "atual" {}

resource "azapi_resource_action" "registro_provedor" {
  for_each    = var.provedores_de_recursos
  type        = "Microsoft.Resources/providers@2021-04-01"
  resource_id = "/subscriptions/${var.subscription_id}/providers/${each.key}"
  action      = "register"
  method      = "POST"
}

resource "azurerm_resource_group" "bootstrap" {
  name     = "rg-xyz-plataforma-bootstrap-brs"
  location = var.location
  tags     = var.tags

  depends_on = [azapi_resource_action.registro_provedor]
}
