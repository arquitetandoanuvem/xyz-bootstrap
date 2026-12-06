resource "azurerm_federated_identity_credential" "github" {
  for_each                  = local.federacoes
  name                      = each.value.nome
<<<<<<< HEAD
=======
  resource_group_name       = azurerm_resource_group.bootstrap.name
>>>>>>> 3576dde3b4799b48b80cc7bfd0b854521d070317
  user_assigned_identity_id = azurerm_user_assigned_identity.conta[each.value.conta].id
  audience                  = ["api://AzureADTokenExchange"]
  issuer                    = "https://token.actions.githubusercontent.com"
  subject                   = each.value.subject
}
