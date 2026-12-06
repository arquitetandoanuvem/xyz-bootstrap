mock_provider "azurerm" {
  override_during = plan
  source          = "./tests/mocks/azurerm"
}

mock_provider "azapi" {
  override_during = plan
  source          = "./tests/mocks/azapi"
}

mock_provider "azuread" {
  override_during = plan
  source          = "./tests/mocks/azuread"
}

variables {
  subscription_id = "00000000-0000-0000-0000-000000000000"
  github_owner    = { nome = "empresa-xyz", id = 1000 }
  repositorios = {
    bootstrap     = { nome = "xyz-bootstrap", id = 101 }
    landing_zones = { nome = "xyz-landing-zones", id = 102 }
    lz_aplicacao  = { nome = "xyz-lz-aplicacao", id = 103 }
    aplicacao     = { nome = "xyz-aplicacao", id = 104 }
  }
  github_app               = { app_id = "123", installation_id = "456" }
  github_app_chave_privada = "chave-de-teste"
}

run "runner_sem_entrada_e_com_saida_fixa" {
  command = plan

  variables {
    runner_imagem_tag = "2.330.0-abc1234"
  }

  assert {
    condition = alltrue([
      for n in azurerm_network_security_group.cicd : anytrue([
        for r in n.security_rule : r.direction == "Inbound" && r.access == "Deny" && r.source_address_prefix == "Internet" && r.destination_port_range == "*"
      ])
    ]) && length(azurerm_network_security_group.cicd) == 2
    error_message = "NSG negando entrada da internet nas duas sub-redes."
  }

  assert {
    condition     = azurerm_subnet.runner.default_outbound_access_enabled == false && azurerm_subnet.pe.default_outbound_access_enabled == false
    error_message = "Sem saída padrão nas sub-redes."
  }

  assert {
    condition     = azurerm_subnet_nat_gateway_association.runner.nat_gateway_id == azurerm_nat_gateway.cicd.id && azurerm_public_ip.nat.allocation_method == "Static"
    error_message = "Saída do runner só pela NAT Gateway, com IP fixo."
  }

  assert {
    condition     = azurerm_container_app_environment.cicd.internal_load_balancer_enabled && azurerm_container_app_environment.cicd.public_network_access == "Disabled"
    error_message = "Ambiente do runner sem entrada pública."
  }

  assert {
    condition     = azurerm_subnet.runner.address_prefixes == tolist(["10.9.0.0/27"]) && azurerm_subnet.pe.address_prefixes == tolist(["10.9.0.32/27"])
    error_message = "Endereçamento do contrato."
  }
}

run "dns_provisorio_no_bootstrap" {
  command = plan

  assert {
    condition     = toset([for z in azurerm_private_dns_zone.provisoria : z.name]) == toset(["privatelink.blob.core.windows.net", "privatelink.vaultcore.azure.net", "privatelink.azurecr.io"])
    error_message = "Três zonas provisórias."
  }

  assert {
    condition     = alltrue([for z in azurerm_private_dns_zone.provisoria : z.resource_group_name == "rg-xyz-plataforma-bootstrap-brs"])
    error_message = "Zonas provisórias no RG do bootstrap."
  }

  assert {
    condition = alltrue([
      for k, l in azurerm_private_dns_zone_virtual_network_link.cicd :
<<<<<<< HEAD
      l.private_dns_zone_id == azurerm_private_dns_zone.provisoria[k].id && l.name == "link-xyz-cicd-brs" && l.registration_enabled == false
=======
      l.resource_group_name == "rg-xyz-plataforma-bootstrap-brs" && l.name == "link-xyz-cicd-brs" && l.registration_enabled == false
>>>>>>> 3576dde3b4799b48b80cc7bfd0b854521d070317
    ]) && length(azurerm_private_dns_zone_virtual_network_link.cicd) == 3
    error_message = "VNet de CI/CD ligada às zonas provisórias."
  }

  assert {
    condition = alltrue([
      for k, pe in azurerm_private_endpoint.privado :
      pe.private_dns_zone_group[0].private_dns_zone_ids == tolist([azurerm_private_dns_zone.provisoria[k].id])
    ])
    error_message = "Endpoints registrados nas zonas provisórias."
  }
}

run "dns_no_hub" {
  command = plan

  variables {
    dns_no_hub = true
  }

  assert {
    condition     = length(azurerm_private_dns_zone.provisoria) == 0
    error_message = "Nenhuma zona no RG do bootstrap."
  }

  assert {
    condition = alltrue([
<<<<<<< HEAD
      for k, l in azurerm_private_dns_zone_virtual_network_link.cicd : l.private_dns_zone_id == data.azurerm_private_dns_zone.hub[k].id && l.name == "link-xyz-cicd-brs"
=======
      for k, l in azurerm_private_dns_zone_virtual_network_link.cicd : l.resource_group_name == "rg-xyz-lz-rede-brs" && l.name == "link-xyz-cicd-brs"
>>>>>>> 3576dde3b4799b48b80cc7bfd0b854521d070317
    ]) && length(azurerm_private_dns_zone_virtual_network_link.cicd) == 3
    error_message = "VNet de CI/CD ligada às zonas do hub."
  }

  assert {
    condition = alltrue([
      for k, pe in azurerm_private_endpoint.privado :
      pe.private_dns_zone_group[0].private_dns_zone_ids == tolist([data.azurerm_private_dns_zone.hub[k].id])
    ])
    error_message = "Endpoints registrados nas zonas do hub."
  }

  assert {
    condition     = alltrue([for z in data.azurerm_private_dns_zone.hub : z.resource_group_name == "rg-xyz-lz-rede-brs"])
    error_message = "Zonas lidas do RG de rede."
  }
}
