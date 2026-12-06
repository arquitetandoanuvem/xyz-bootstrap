resource "azurerm_private_dns_zone" "provisoria" {
  for_each            = var.dns_no_hub ? {} : local.zonas_dns
  name                = each.value
  resource_group_name = azurerm_resource_group.bootstrap.name
  tags                = var.tags
}

data "azurerm_private_dns_zone" "hub" {
  for_each            = var.dns_no_hub ? local.zonas_dns : {}
  name                = each.value
  resource_group_name = local.rg_rede_hub
}

resource "azurerm_private_dns_zone_virtual_network_link" "cicd" {
<<<<<<< HEAD
  for_each             = local.zonas_dns
  name                 = "link-xyz-cicd-brs"
  private_dns_zone_id  = local.zona_id[each.key]
  virtual_network_id   = azurerm_virtual_network.cicd.id
  registration_enabled = false
  tags                 = var.tags
=======
  for_each              = local.zonas_dns
  name                  = "link-xyz-cicd-brs"
  resource_group_name   = var.dns_no_hub ? local.rg_rede_hub : azurerm_resource_group.bootstrap.name
  private_dns_zone_name = each.value
  virtual_network_id    = azurerm_virtual_network.cicd.id
  registration_enabled  = false
  tags                  = var.tags
>>>>>>> 3576dde3b4799b48b80cc7bfd0b854521d070317

  depends_on = [azurerm_private_dns_zone.provisoria]
}

resource "azurerm_private_endpoint" "privado" {
  for_each                      = local.acesso_privado
  name                          = "pe-xyz-cicd-${each.key}-brs"
  location                      = azurerm_resource_group.bootstrap.location
  resource_group_name           = azurerm_resource_group.bootstrap.name
  subnet_id                     = azurerm_subnet.pe.id
  custom_network_interface_name = "nic-pe-xyz-cicd-${each.key}-brs"
  tags                          = var.tags

  private_service_connection {
    name                           = "psc-xyz-cicd-${each.key}-brs"
    private_connection_resource_id = each.value.recurso
    subresource_names              = [each.value.subrecurso]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "padrao"
    private_dns_zone_ids = [local.zona_id[each.key]]
  }
}
