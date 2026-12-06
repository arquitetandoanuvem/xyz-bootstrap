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
  ips_administracao        = []
  runner_imagem_tag        = null
  dns_no_hub               = false
  key_vault_protegido      = false
  key_vault_geracao        = 1
}

run "nomes_e_tags" {
  command = plan

  variables {
    runner_imagem_tag = "2.330.0-abc1234"
  }

  assert {
    condition = (
      azurerm_resource_group.bootstrap.name == "rg-xyz-plataforma-bootstrap-brs" &&
      azurerm_container_app_environment.cicd.infrastructure_resource_group_name == "rg-xyz-plataforma-bootstrap-aca-brs" &&
      azurerm_user_assigned_identity.runner.name == "id-xyz-cicd-runner-brs" &&
      azurerm_virtual_network.cicd.name == "vnet-xyz-cicd-brs" &&
      azurerm_subnet.runner.name == "snet-xyz-cicd-runner-brs" &&
      azurerm_subnet.pe.name == "snet-xyz-cicd-pe-brs" &&
      toset([for n in azurerm_network_security_group.cicd : n.name]) == toset(["nsg-xyz-cicd-runner-brs", "nsg-xyz-cicd-pe-brs"]) &&
      azurerm_nat_gateway.cicd.name == "ng-xyz-cicd-brs" &&
      azurerm_public_ip.nat.name == "pip-xyz-cicd-nat-brs" &&
      toset([for p in azurerm_private_endpoint.privado : p.name]) == toset(["pe-xyz-cicd-estado-brs", "pe-xyz-cicd-kv-brs", "pe-xyz-cicd-acr-brs"]) &&
      azurerm_log_analytics_workspace.cicd.name == "log-xyz-cicd-brs" &&
      azurerm_container_app_environment.cicd.name == "cae-xyz-cicd-brs"
    )
    error_message = "Nomes conforme a convenção publicada."
  }

  assert {
    condition = (
      can(regex("^stxyztfstatebrs[0-9a-f]{6}$", azurerm_storage_account.estado.name)) &&
      can(regex("^kv-xyz-cicd-brs-[0-9a-f]{6}$", azurerm_key_vault.cicd.name)) &&
      can(regex("^acrxyzcicdbrs[0-9a-f]{6}$", azurerm_container_registry.cicd.name)) &&
      local.sufixo == substr(md5("00000000-0000-0000-0000-000000000000"), 0, 6)
    )
    error_message = "Nomes globais com o sufixo calculável a partir da assinatura."
  }

  assert {
    condition = alltrue([
      for t in concat(
        [azurerm_resource_group.bootstrap.tags, azurerm_storage_account.estado.tags, azurerm_virtual_network.cicd.tags,
          azurerm_public_ip.nat.tags, azurerm_nat_gateway.cicd.tags, azurerm_key_vault.cicd.tags, azurerm_container_registry.cicd.tags,
        azurerm_log_analytics_workspace.cicd.tags, azurerm_container_app_environment.cicd.tags, azurerm_user_assigned_identity.runner.tags],
        [for i in azurerm_user_assigned_identity.conta : i.tags],
        [for n in azurerm_network_security_group.cicd : n.tags],
        [for p in azurerm_private_endpoint.privado : p.tags],
        [for z in azurerm_private_dns_zone.provisoria : z.tags],
        [for j in azurerm_container_app_job.runner : j.tags],
      ) : length(setsubtract(["LandingZone", "CostCenter", "Owner", "DataClass", "Environment"], keys(t))) == 0
    ])
    error_message = "Tags obrigatórias em todos os recursos."
  }

  assert {
    condition = alltrue([
      for l in concat(
        [azurerm_resource_group.bootstrap.location, azurerm_storage_account.estado.location, azurerm_virtual_network.cicd.location,
          azurerm_key_vault.cicd.location, azurerm_container_registry.cicd.location, azurerm_container_app_environment.cicd.location,
        azurerm_nat_gateway.cicd.location, azurerm_public_ip.nat.location, azurerm_log_analytics_workspace.cicd.location],
        [for i in azurerm_user_assigned_identity.conta : i.location],
        [for p in azurerm_private_endpoint.privado : p.location],
        [for j in azurerm_container_app_job.runner : j.location],
      ) : l == "brazilsouth"
    ])
    error_message = "Tudo em Brazil South."
  }
}

run "provedores_registrados" {
  command = plan

  assert {
    condition     = toset(keys(azapi_resource_action.registro_provedor)) == var.provedores_de_recursos
    error_message = "Um registro por provedor da lista."
  }

  assert {
    condition = alltrue([
      for k, r in azapi_resource_action.registro_provedor :
      r.action == "register" && r.method == "POST" && r.resource_id == "/subscriptions/00000000-0000-0000-0000-000000000000/providers/${k}"
    ])
    error_message = "Registro explícito de cada provedor na assinatura."
  }
}

run "saidas_por_repositorio" {
  command = plan

  assert {
    condition = { for k, v in output.segredos_github : k => toset(keys(v)) } == {
      bootstrap     = toset(["AZURE_TENANT_ID", "AZURE_SUBSCRIPTION_ID", "AZURE_CLIENT_ID_IMAGENS", "ACR_CICD"])
      landing_zones = toset(["AZURE_TENANT_ID", "AZURE_SUBSCRIPTION_ID", "AZURE_CLIENT_ID_PLAN", "AZURE_CLIENT_ID_APPLY", "AZURE_CLIENT_ID_IMAGENS"])
      lz_aplicacao  = toset(["AZURE_TENANT_ID", "AZURE_SUBSCRIPTION_ID", "AZURE_CLIENT_ID_PLAN", "AZURE_CLIENT_ID_APPLY"])
      aplicacao     = toset(["AZURE_TENANT_ID", "AZURE_SUBSCRIPTION_ID", "AZURE_CLIENT_ID_IMAGENS"])
    }
    error_message = "Segredos do GitHub por repositório."
  }

  assert {
    condition = alltrue([
      for k, c in { bootstrap = "tfstate-bootstrap", landing_zones = "tfstate-landing-zones", lz_aplicacao = "tfstate-lz-aplicacao" } :
      strcontains(output.backend_hcl[k], "container_name       = \"${c}\"") && strcontains(output.backend_hcl[k], "use_azuread_auth     = true")
    ]) && length(output.backend_hcl) == 3
    error_message = "backend.hcl de cada repositório com o seu container."
  }

  assert {
    condition     = output.runner.rotulo == "xyz-plataforma"
    error_message = "Rótulo do runner publicado."
  }
}
