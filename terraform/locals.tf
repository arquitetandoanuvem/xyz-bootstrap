locals {
  sufixo      = substr(md5(var.subscription_id), 0, 6)
  assinatura  = data.azurerm_subscription.atual.id
  rg_rede_hub = "rg-xyz-lz-rede-brs"

  repositorio_completo = { for k, r in var.repositorios : k => "${var.github_owner.nome}/${r.nome}" }
  prefixo_subject      = { for k, r in var.repositorios : k => "repo:${var.github_owner.nome}@${var.github_owner.id}/${r.nome}@${r.id}" }

  contas = {
    lz-plan       = { repositorio = "landing_zones", contextos = ["pull_request", "ref:refs/heads/main"] }
    lz-apply      = { repositorio = "landing_zones", contextos = ["environment:producao", "environment:destruicao"] }
    app-plan      = { repositorio = "lz_aplicacao", contextos = ["pull_request", "ref:refs/heads/main"] }
    app-apply     = { repositorio = "lz_aplicacao", contextos = ["environment:producao", "environment:destruicao"] }
    runner-imagem = { repositorio = "bootstrap", contextos = ["environment:release"] }
    lz-imagens    = { repositorio = "landing_zones", contextos = ["environment:release"] }
    app-release   = { repositorio = "aplicacao", contextos = ["environment:release"] }
  }

  federacoes = merge([
    for conta, c in local.contas : {
      for contexto in c.contextos : "${conta}/${contexto}" => {
        conta   = conta
        nome    = "${conta}-${replace(replace(contexto, ":", "-"), "/", "-")}"
        subject = "${local.prefixo_subject[c.repositorio]}:${contexto}"
      }
    }
  ]...)

  containers = {
    bootstrap     = "tfstate-bootstrap"
    landing_zones = "tfstate-landing-zones"
    lz_aplicacao  = "tfstate-lz-aplicacao"
  }

  papeis_privilegiados = join(", ", [
    "8e3af657-a8ff-443c-a75c-2fe8c4bcb635",
    "18d7d88d-d35e-4fb5-a5c3-7773c20a72d9",
    "f58310d9-a9f6-439a-9e8d-f62e7b41a168",
  ])

  condicao_rbac = join(" AND ", [
    "((!(ActionMatches{'Microsoft.Authorization/roleAssignments/write'})) OR (@Request[Microsoft.Authorization/roleAssignments:RoleDefinitionId] ForAnyOfAllValues:GuidNotEquals {${local.papeis_privilegiados}}))",
    "((!(ActionMatches{'Microsoft.Authorization/roleAssignments/delete'})) OR (@Resource[Microsoft.Authorization/roleAssignments:RoleDefinitionId] ForAnyOfAllValues:GuidNotEquals {${local.papeis_privilegiados}}))",
  ])

  permissoes = {
    "lz-plan/leitura"          = { conta = "lz-plan", papel = "Reader", alvo = "assinatura", condicao = null }
    "lz-plan/estado"           = { conta = "lz-plan", papel = "Storage Blob Data Contributor", alvo = "container:landing_zones", condicao = null }
    "lz-apply/escrita"         = { conta = "lz-apply", papel = "Contributor", alvo = "assinatura", condicao = null }
    "lz-apply/politicas"       = { conta = "lz-apply", papel = "Resource Policy Contributor", alvo = "assinatura", condicao = null }
    "lz-apply/rbac"            = { conta = "lz-apply", papel = "Role Based Access Control Administrator", alvo = "assinatura", condicao = local.condicao_rbac }
    "lz-apply/estado"          = { conta = "lz-apply", papel = "Storage Blob Data Contributor", alvo = "container:landing_zones", condicao = null }
    "app-plan/estado"          = { conta = "app-plan", papel = "Storage Blob Data Contributor", alvo = "container:lz_aplicacao", condicao = null }
    "app-apply/estado"         = { conta = "app-apply", papel = "Storage Blob Data Contributor", alvo = "container:lz_aplicacao", condicao = null }
    "runner-imagem/importacao" = { conta = "runner-imagem", papel = "xyz-acr-importar-imagens", alvo = "acr_cicd", condicao = null }
  }

  escopos = merge(
    { assinatura = local.assinatura, acr_cicd = azurerm_container_registry.cicd.id },
    { for k, c in azurerm_storage_container.tfstate : "container:${k}" => c.id },
  )

  papeis_customizados = {
    "xyz-acr-importar-imagens" = azurerm_role_definition.importar_imagens.role_definition_resource_id
  }

  acesso_privado = {
    estado = { zona = "privatelink.blob.core.windows.net", subrecurso = "blob", recurso = azurerm_storage_account.estado.id }
    kv     = { zona = "privatelink.vaultcore.azure.net", subrecurso = "vault", recurso = azurerm_key_vault.cicd.id }
    acr    = { zona = "privatelink.azurecr.io", subrecurso = "registry", recurso = azurerm_container_registry.cicd.id }
  }

  zonas_dns = { for k, v in local.acesso_privado : k => v.zona }

  zona_id = {
    for k in keys(local.zonas_dns) : k => var.dns_no_hub ? data.azurerm_private_dns_zone.hub[k].id : azurerm_private_dns_zone.provisoria[k].id
  }

  rede_publica = length(var.ips_administracao) > 0

  runner_sufixo = {
    landing_zones = "lz"
    lz_aplicacao  = "app"
  }

  runner_jobs = var.runner_imagem_tag == null ? toset([]) : var.runner_repositorios
}
