resource "azurerm_federated_identity_credential" "github" {
  for_each                  = local.federacoes
  name                      = each.value.nome
  resource_group_name       = azurerm_resource_group.bootstrap.name
  user_assigned_identity_id = azurerm_user_assigned_identity.conta[each.value.conta].id
  audience                  = ["api://AzureADTokenExchange"]
  issuer                    = "https://token.actions.githubusercontent.com"
  subject                   = each.value.subject
}
