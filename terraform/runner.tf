resource "azurerm_user_assigned_identity" "runner" {
  name                = "id-xyz-cicd-runner-brs"
  location            = azurerm_resource_group.bootstrap.location
  resource_group_name = azurerm_resource_group.bootstrap.name
  tags                = var.tags
}

resource "azurerm_log_analytics_workspace" "cicd" {
  name                = "log-xyz-cicd-brs"
  location            = azurerm_resource_group.bootstrap.location
  resource_group_name = azurerm_resource_group.bootstrap.name
  sku                 = "PerGB2018"
  retention_in_days   = 30
  daily_quota_gb      = 0.5
  tags                = var.tags
}

resource "azurerm_container_app_environment" "cicd" {
  name                               = "cae-xyz-cicd-brs"
  location                           = azurerm_resource_group.bootstrap.location
  resource_group_name                = azurerm_resource_group.bootstrap.name
  infrastructure_subnet_id           = azurerm_subnet.runner.id
  infrastructure_resource_group_name = "rg-xyz-plataforma-bootstrap-aca-brs"
  internal_load_balancer_enabled     = true
  public_network_access              = "Disabled"
  logs_destination                   = "log-analytics"
  log_analytics_workspace_id         = azurerm_log_analytics_workspace.cicd.id
  tags                               = var.tags

  workload_profile {
    name                  = "Consumption"
    workload_profile_type = "Consumption"
  }

  depends_on = [azurerm_subnet_nat_gateway_association.runner, azurerm_subnet_network_security_group_association.runner]
}

resource "azurerm_container_app_job" "runner" {
  for_each                     = local.runner_jobs
  name                         = "caj-xyz-cicd-runner-${local.runner_sufixo[each.key]}-brs"
  location                     = azurerm_resource_group.bootstrap.location
  resource_group_name          = azurerm_resource_group.bootstrap.name
  container_app_environment_id = azurerm_container_app_environment.cicd.id
  workload_profile_name        = "Consumption"
  replica_timeout_in_seconds   = 5400
  replica_retry_limit          = 0
  tags                         = var.tags

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.runner.id]
  }

  secret {
    name                = "github-app-chave"
    key_vault_secret_id = azurerm_key_vault_secret.github_app.versionless_id
    identity            = azurerm_user_assigned_identity.runner.id
  }

  registry {
    server   = azurerm_container_registry.cicd.login_server
    identity = azurerm_user_assigned_identity.runner.id
  }

  event_trigger_config {
    parallelism              = 1
    replica_completion_count = 1

    scale {
      min_executions              = 0
      max_executions              = 3
      polling_interval_in_seconds = 20

      rules {
        name             = "fila-github"
        custom_rule_type = "github-runner"
        metadata = {
          owner                     = var.github_owner.nome
          repos                     = var.repositorios[each.key].nome
          runnerScope               = "repo"
          labels                    = var.runner_rotulo
          targetWorkflowQueueLength = "1"
          enableEtags               = "true"
          applicationID             = var.github_app.app_id
          installationID            = var.github_app.installation_id
        }

        authentication {
          secret_name       = "github-app-chave"
          trigger_parameter = "appKey"
        }
      }
    }
  }

  template {
    container {
      name   = "runner"
      image  = "${azurerm_container_registry.cicd.login_server}/xyz-github-runner:${var.runner_imagem_tag}"
      cpu    = 2
      memory = "4Gi"

      env {
        name  = "GITHUB_REPOSITORIO"
        value = local.repositorio_completo[each.key]
      }

      env {
        name  = "GITHUB_APP_ID"
        value = var.github_app.app_id
      }

      env {
        name  = "GITHUB_APP_INSTALLATION_ID"
        value = var.github_app.installation_id
      }

      env {
        name        = "GITHUB_APP_CHAVE"
        secret_name = "github-app-chave"
      }

      env {
        name  = "RUNNER_ROTULOS"
        value = var.runner_rotulo
      }

      env {
        name  = "RUNNER_PREFIXO"
        value = "xyz-${local.runner_sufixo[each.key]}"
      }
    }
  }

  depends_on = [azurerm_role_assignment.runner_kv, azurerm_role_assignment.runner_acr, azurerm_private_endpoint.privado]
}

resource "azapi_update_resource" "runner_identidade" {
  for_each    = azurerm_container_app_job.runner
  type        = "Microsoft.App/jobs@2025-01-01"
  resource_id = each.value.id

  body = {
    properties = {
      configuration = {
        identitySettings = [
          {
            identity  = azurerm_user_assigned_identity.runner.id
            lifecycle = "None"
          }
        ]
      }
    }
  }
}
