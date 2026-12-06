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

run "runner_antes_da_imagem" {
  command = plan

  assert {
    condition     = length(azurerm_container_app_job.runner) == 0 && length(azapi_update_resource.runner_identidade) == 0
    error_message = "Sem runner_imagem_tag, nenhum job."
  }
}

run "runner_por_repositorio" {
  command = plan

  variables {
    runner_imagem_tag = "2.330.0-abc1234"
  }

  assert {
    condition     = toset([for j in azurerm_container_app_job.runner : j.name]) == toset(["caj-xyz-cicd-runner-lz-brs", "caj-xyz-cicd-runner-app-brs"])
    error_message = "Um job por repositório atendido."
  }

  assert {
    condition = alltrue([
      for k, j in azurerm_container_app_job.runner :
      j.event_trigger_config[0].scale[0].rules[0].metadata.repos == var.repositorios[k].nome &&
      j.event_trigger_config[0].scale[0].rules[0].metadata.runnerScope == "repo" &&
      j.event_trigger_config[0].scale[0].rules[0].metadata.owner == "empresa-xyz" &&
      j.event_trigger_config[0].scale[0].rules[0].custom_rule_type == "github-runner"
    ])
    error_message = "Cada scaler observa um único repositório."
  }

  assert {
    condition = alltrue([
      for k, j in azurerm_container_app_job.runner :
      one([for e in j.template[0].container[0].env : e.value if e.name == "GITHUB_REPOSITORIO"]) == "empresa-xyz/${var.repositorios[k].nome}"
    ])
    error_message = "Cada contêiner se registra no seu repositório."
  }

  assert {
    condition = alltrue([
      for j in azurerm_container_app_job.runner :
      j.template[0].container[0].image == "acrxyzcicdbrs.azurecr.io/xyz-github-runner:2.330.0-abc1234" &&
      j.event_trigger_config[0].parallelism == 1 && j.event_trigger_config[0].replica_completion_count == 1 && j.replica_retry_limit == 0
    ])
    error_message = "Imagem própria do ACR do CI/CD, um contêiner por job, sem nova tentativa."
  }
}

run "runner_nunca_no_repositorio_publico" {
  command = plan

  variables {
    runner_repositorios = ["landing_zones", "aplicacao"]
  }

  expect_failures = [var.runner_repositorios]
}

run "identidade_do_runner_fora_dos_jobs" {
  command = plan

  variables {
    runner_imagem_tag = "2.330.0-abc1234"
  }

  assert {
    condition     = keys(azapi_update_resource.runner_identidade) == keys(azurerm_container_app_job.runner)
    error_message = "Todo job tem a configuração de identidade."
  }

  assert {
    condition = alltrue([
      for u in azapi_update_resource.runner_identidade :
      u.body.properties.configuration.identitySettings == [{ identity = azurerm_user_assigned_identity.runner.id, lifecycle = "None" }]
    ])
    error_message = "A identidade do runner não fica disponível para o código dos jobs."
  }

  assert {
    condition     = alltrue([for u in azapi_update_resource.runner_identidade : startswith(u.type, "Microsoft.App/jobs@")])
    error_message = "Aplicado sobre o job do Container Apps."
  }
}
