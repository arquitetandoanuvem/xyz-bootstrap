resource "azurerm_user_assigned_identity" "conta" {
  for_each            = local.contas
  name                = "id-xyz-gh-${each.key}"
  location            = azurerm_resource_group.bootstrap.location
  resource_group_name = azurerm_resource_group.bootstrap.name
  tags                = var.tags
}
