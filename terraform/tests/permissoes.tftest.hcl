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

run "plan_so_le" {
  command = plan

  assert {
    condition = alltrue([
      for p in local.permissoes :
      (p.papel == "Reader" && p.alvo == "assinatura") ||
      (p.papel == "Storage Blob Data Contributor" && p.alvo == "container:${local.contas[p.conta].repositorio}")
      if endswith(p.conta, "-plan")
    ])
    error_message = "Contas de plan só leem a assinatura e escrevem apenas no próprio container de estado."
  }

  assert {
    condition     = toset([for p in local.permissoes : p.papel if p.conta == "lz-plan"]) == toset(["Reader", "Storage Blob Data Contributor"])
    error_message = "lz-plan: Reader e Blob Data Contributor."
  }

  assert {
    condition     = toset([for p in local.permissoes : p.papel if p.conta == "app-plan"]) == toset(["Storage Blob Data Contributor"])
    error_message = "app-plan: só o container; a leitura vem do repositório 2."
  }
}

run "escopo_por_repositorio" {
  command = plan

  assert {
    condition = alltrue([
      for p in local.permissoes :
      p.alvo == "assinatura" ||
      p.alvo == "container:${local.contas[p.conta].repositorio}" ||
      (p.alvo == "acr_cicd" && local.contas[p.conta].repositorio == "bootstrap")
    ])
    error_message = "Nenhuma conta tem papel no container ou no ACR de outro repositório."
  }

  assert {
    condition     = alltrue([for p in local.permissoes : p.alvo != "assinatura" || p.conta == "lz-plan" || p.conta == "lz-apply"])
    error_message = "Só as contas de xyz-landing-zones recebem papel na assinatura."
  }

  assert {
    condition     = alltrue([for k, a in azurerm_role_assignment.conta : a.principal_type == "ServicePrincipal"])
    error_message = "Atribuições às contas com principal_type ServicePrincipal."
  }
}

run "importacao_so_importa" {
  command = plan

  assert {
    condition     = [for p in local.permissoes : p if contains(["lz-imagens", "app-release"], p.conta)] == []
    error_message = "lz-imagens e app-release não recebem papel no bootstrap."
  }

  assert {
    condition     = [for p in local.permissoes : "${p.papel}@${p.alvo}" if p.conta == "runner-imagem"] == ["xyz-acr-importar-imagens@acr_cicd"]
    error_message = "runner-imagem só importa no ACR do CI/CD."
  }
}

run "papel_de_importacao_unico" {
  command = plan

  assert {
    condition     = azurerm_role_definition.importar_imagens.name == "xyz-acr-importar-imagens"
    error_message = "Nome do papel conforme o contrato."
  }

  assert {
    condition = toset(azurerm_role_definition.importar_imagens.permissions[0].actions) == toset([
      "Microsoft.ContainerRegistry/registries/read",
      "Microsoft.ContainerRegistry/registries/importImage/action",
    ]) && length(coalesce(azurerm_role_definition.importar_imagens.permissions[0].data_actions, [])) == 0
    error_message = "Só leitura do registro e importação."
  }

  assert {
    condition = (
      azurerm_role_definition.importar_imagens.scope == "/subscriptions/00000000-0000-0000-0000-000000000000" &&
      azurerm_role_definition.importar_imagens.assignable_scopes == tolist(["/subscriptions/00000000-0000-0000-0000-000000000000"])
    )
    error_message = "Definido na assinatura, atribuível pelos repositórios 2 e 3 no seu ACR."
  }
}

run "papel_de_peering_unico" {
  command = plan

  assert {
    condition     = azurerm_role_definition.peering_hub.name == "xyz-rede-peering-hub"
    error_message = "Nome do papel conforme o contrato."
  }

  assert {
    condition = toset(azurerm_role_definition.peering_hub.permissions[0].actions) == toset([
      "Microsoft.Network/virtualNetworks/read",
      "Microsoft.Network/virtualNetworks/peer/action",
      "Microsoft.Network/virtualNetworks/virtualNetworkPeerings/read",
      "Microsoft.Network/virtualNetworks/virtualNetworkPeerings/write",
      "Microsoft.Network/virtualNetworks/virtualNetworkPeerings/delete",
    ])
    error_message = "Só peering na VNet."
  }

  assert {
    condition     = azurerm_role_definition.peering_hub.assignable_scopes == tolist(["/subscriptions/00000000-0000-0000-0000-000000000000"])
    error_message = "Atribuível pelo repositório 2 na VNet do hub."
  }
}

run "rbac_do_apply_com_condicao" {
  command = plan

  assert {
    condition     = local.permissoes["lz-apply/rbac"].papel == "Role Based Access Control Administrator"
    error_message = "lz-apply administra atribuições."
  }

  assert {
    condition = alltrue([
      for guid in [
        "8e3af657-a8ff-443c-a75c-2fe8c4bcb635",
        "18d7d88d-d35e-4fb5-a5c3-7773c20a72d9",
        "f58310d9-a9f6-439a-9e8d-f62e7b41a168",
      ] : length(regexall(guid, azurerm_role_assignment.conta["lz-apply/rbac"].condition)) == 2
    ]) && azurerm_role_assignment.conta["lz-apply/rbac"].condition_version == "2.0"
    error_message = "Sem atribuir nem remover Owner, User Access Administrator e RBAC Administrator."
  }

  assert {
    condition     = alltrue([for k, p in local.permissoes : p.condicao == null if k != "lz-apply/rbac"])
    error_message = "Só a atribuição de RBAC leva condição."
  }
}

run "administrador_so_no_estado_do_bootstrap" {
  command = plan

  assert {
    condition = (
      azurerm_role_assignment.administrador_estado.role_definition_name == "Storage Blob Data Contributor" &&
      azurerm_role_assignment.administrador_estado.scope == azurerm_storage_container.tfstate["bootstrap"].id &&
      azurerm_role_assignment.administrador_estado.principal_id == "22222222-2222-2222-2222-222222222222"
    )
    error_message = "O administrador escreve só em tfstate-bootstrap."
  }

  assert {
    condition     = [for p in local.permissoes : p if p.alvo == "container:bootstrap"] == []
    error_message = "Nenhuma conta de pipeline alcança o estado do bootstrap."
  }
}
