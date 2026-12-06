resource "azurerm_virtual_network" "cicd" {
  name                = "vnet-xyz-cicd-brs"
  location            = azurerm_resource_group.bootstrap.location
  resource_group_name = azurerm_resource_group.bootstrap.name
  address_space       = ["10.9.0.0/24"]
  tags                = var.tags
}

resource "azurerm_subnet" "runner" {
  name                            = "snet-xyz-cicd-runner-brs"
  resource_group_name             = azurerm_resource_group.bootstrap.name
  virtual_network_name            = azurerm_virtual_network.cicd.name
  address_prefixes                = ["10.9.0.0/27"]
  default_outbound_access_enabled = false

  delegation {
    name = "container-apps"

    service_delegation {
      name    = "Microsoft.App/environments"
      actions = ["Microsoft.Network/virtualNetworks/subnets/join/action"]
    }
  }
}

resource "azurerm_subnet" "pe" {
  name                              = "snet-xyz-cicd-pe-brs"
  resource_group_name               = azurerm_resource_group.bootstrap.name
  virtual_network_name              = azurerm_virtual_network.cicd.name
  address_prefixes                  = ["10.9.0.32/27"]
  default_outbound_access_enabled   = false
  private_endpoint_network_policies = "Enabled"
}

resource "azurerm_network_security_group" "cicd" {
  for_each            = toset(["runner", "pe"])
  name                = "nsg-xyz-cicd-${each.key}-brs"
  location            = azurerm_resource_group.bootstrap.location
  resource_group_name = azurerm_resource_group.bootstrap.name
  tags                = var.tags

  security_rule {
    name                       = "nega-entrada-internet"
    priority                   = 4000
    direction                  = "Inbound"
    access                     = "Deny"
    protocol                   = "*"
    source_address_prefix      = "Internet"
    source_port_range          = "*"
    destination_address_prefix = "*"
    destination_port_range     = "*"
  }
}

resource "azurerm_subnet_network_security_group_association" "runner" {
  subnet_id                 = azurerm_subnet.runner.id
  network_security_group_id = azurerm_network_security_group.cicd["runner"].id
}

resource "azurerm_subnet_network_security_group_association" "pe" {
  subnet_id                 = azurerm_subnet.pe.id
  network_security_group_id = azurerm_network_security_group.cicd["pe"].id
}

resource "azurerm_public_ip" "nat" {
  name                = "pip-xyz-cicd-nat-brs"
  location            = azurerm_resource_group.bootstrap.location
  resource_group_name = azurerm_resource_group.bootstrap.name
  allocation_method   = "Static"
  sku                 = "Standard"
  zones               = ["1", "2", "3"]
  tags                = var.tags
}

resource "azurerm_nat_gateway" "cicd" {
  name                = "ng-xyz-cicd-brs"
  location            = azurerm_resource_group.bootstrap.location
  resource_group_name = azurerm_resource_group.bootstrap.name
  sku_name            = "Standard"
  tags                = var.tags
}

resource "azurerm_nat_gateway_public_ip_association" "cicd" {
  nat_gateway_id       = azurerm_nat_gateway.cicd.id
  public_ip_address_id = azurerm_public_ip.nat.id
}

resource "azurerm_subnet_nat_gateway_association" "runner" {
  subnet_id      = azurerm_subnet.runner.id
  nat_gateway_id = azurerm_nat_gateway.cicd.id
}
