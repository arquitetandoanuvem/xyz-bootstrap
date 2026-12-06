locals {
  comuns = {
    AZURE_TENANT_ID       = data.azurerm_subscription.atual.tenant_id
    AZURE_SUBSCRIPTION_ID = data.azurerm_subscription.atual.subscription_id
  }
  client_id = { for k, i in azurerm_user_assigned_identity.conta : k => i.client_id }
}

output "segredos_github" {
  value = {
    bootstrap = merge(local.comuns, {
      AZURE_CLIENT_ID_IMAGENS = local.client_id["runner-imagem"]
      ACR_CICD                = azurerm_container_registry.cicd.name
    })
    landing_zones = merge(local.comuns, {
      AZURE_CLIENT_ID_PLAN    = local.client_id["lz-plan"]
      AZURE_CLIENT_ID_APPLY   = local.client_id["lz-apply"]
      AZURE_CLIENT_ID_IMAGENS = local.client_id["lz-imagens"]
    })
    lz_aplicacao = merge(local.comuns, {
      AZURE_CLIENT_ID_PLAN  = local.client_id["app-plan"]
      AZURE_CLIENT_ID_APPLY = local.client_id["app-apply"]
    })
    aplicacao = merge(local.comuns, {
      AZURE_CLIENT_ID_IMAGENS = local.client_id["app-release"]
    })
  }
}

output "backend_hcl" {
  value = {
    for k, c in azurerm_storage_container.tfstate : k => join("\n", [
      "resource_group_name  = \"${azurerm_resource_group.bootstrap.name}\"",
      "storage_account_name = \"${azurerm_storage_account.estado.name}\"",
      "container_name       = \"${c.name}\"",
      "key                  = \"terraform.tfstate\"",
      "use_azuread_auth     = true",
      "",
    ])
  }
}

output "runner" {
  value = {
    rotulo   = var.runner_rotulo
    ip_saida = azurerm_public_ip.nat.ip_address
    acr      = azurerm_container_registry.cicd.login_server
    jobs     = [for j in azurerm_container_app_job.runner : j.name]
  }
}

output "grupos" {
  value = { for k, g in azuread_group.perfil : k => g.object_id }
}
