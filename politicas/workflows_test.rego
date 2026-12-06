package workflows

import rego.v1

checkout := {"uses": "actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1", "with": {"persist-credentials": false}}

valido := {
	"name": "exemplo",
	"on": {"push": {"branches": ["main"]}},
	"permissions": {"contents": "read"},
	"jobs": {
		"validar": {"runs-on": "ubuntu-24.04", "steps": [checkout, {"run": "terraform fmt -check"}]},
		"publicar": {
			"runs-on": "ubuntu-24.04",
			"environment": "release",
			"permissions": {"contents": "read", "id-token": "write"},
			"steps": [
				checkout,
				{"uses": "azure/login@a641126d1b8aa4d1fa005f4f92df94a3a4c4c906", "with": {"client-id": "${{ secrets.AZURE_CLIENT_ID_IMAGENS }}"}},
				{"env": {"ACR": "${{ secrets.ACR_CICD }}", "TAG": "${{ steps.tag.outputs.valor }}"}, "run": "az acr import --name \"$ACR\" --source x --image \"y:$TAG\" --output none"},
			],
		},
	},
}

com_passo(job, passo) := json.patch(valido, [{"op": "add", "path": sprintf("/jobs/%s/steps/-", [job]), "value": passo}])

falha_com(entrada, prefixo) if {
	some msg in deny with input as entrada
	startswith(msg, prefixo)
}

test_workflow_valido_passa if {
	count(deny) == 0 with input as valido
}

test_sem_permissoes_explicitas_falha if {
	falha_com(json.remove(valido, ["permissions"]), "permissoes_explicitas")
}

test_write_all_falha if {
	falha_com(json.patch(valido, [{"op": "replace", "path": "/permissions", "value": "write-all"}]), "permissoes_explicitas")
}

test_job_write_all_falha if {
	falha_com(json.patch(valido, [{"op": "add", "path": "/jobs/validar/permissions", "value": "write-all"}]), "permissoes_explicitas")
}

test_checkout_com_credenciais_falha if {
	falha_com(com_passo("validar", {"uses": "actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1"}), "checkout_sem_credenciais")
}

test_expressao_no_run_falha if {
	falha_com(com_passo("publicar", {"run": "echo ${{ secrets.ACR_CICD }}"}), "sem_expressao_no_run")
}

test_expressao_de_evento_no_run_falha if {
	falha_com(com_passo("validar", {"run": "echo \"${{ github.event.pull_request.title }}\""}), "sem_expressao_no_run")
}

test_depuracao_falha if {
	falha_com(com_passo("validar", {"run": "set -x\nterraform plan"}), "sem_depuracao")
}

test_depuracao_por_env_falha if {
	falha_com(com_passo("validar", {"env": {"ACTIONS_STEP_DEBUG": "true"}, "run": "true"}), "sem_depuracao")
}

test_tf_log_falha if {
	falha_com(com_passo("validar", {"env": {"TF_LOG": "DEBUG"}, "run": "terraform plan"}), "sem_depuracao")
}

test_az_com_saida_falha if {
	falha_com(com_passo("publicar", {"run": "az account show"}), "az_silencioso")
}

test_az_em_varias_linhas_com_saida_none_passa if {
	count(deny) == 0 with input as com_passo("publicar", {"run": "az acr import --name x \\\n  --source y \\\n  --image z \\\n  --output none"})
}

test_az_com_o_none_passa if {
	count(deny) == 0 with input as com_passo("publicar", {"run": "az acr repository show-tags -n x --repository y -o none"})
}

test_terraform_show_falha if {
	falha_com(com_passo("validar", {"run": "terraform show tfplan"}), "sem_estado_nos_logs")
}

test_terraform_output_falha if {
	falha_com(com_passo("validar", {"run": "terraform output -json"}), "sem_estado_nos_logs")
}

test_terraform_state_falha if {
	falha_com(com_passo("validar", {"run": "terraform state pull"}), "sem_estado_nos_logs")
}

test_artefato_de_plano_falha if {
	falha_com(com_passo("validar", {"uses": "actions/upload-artifact@ea165f8d65b6e75b540449e92b4886f43607fa02", "with": {"path": "terraform/etapa1.tfplan"}}), "sem_artefato_de_estado")
}

test_artefato_de_estado_falha if {
	falha_com(com_passo("validar", {"uses": "actions/upload-artifact@ea165f8d65b6e75b540449e92b4886f43607fa02", "with": {"path": "terraform.tfstate"}}), "sem_artefato_de_estado")
}

test_pull_request_target_falha if {
	falha_com(json.patch(valido, [{"op": "add", "path": "/on/pull_request_target", "value": {}}]), "sem_pull_request_target")
}

test_segredo_fora_de_environment_falha if {
	falha_com(com_passo("validar", {"env": {"X": "${{ secrets.ACR_CICD }}"}, "run": "true"}), "segredo_so_em_environment")
}

test_login_azure_fora_de_environment_falha if {
	falha_com(com_passo("validar", {"uses": "azure/login@a641126d1b8aa4d1fa005f4f92df94a3a4c4c906", "with": {"client-id": "x"}}), "segredo_so_em_environment")
}

test_github_token_fora_de_environment_passa if {
	count(deny) == 0 with input as com_passo("validar", {"env": {"GH_TOKEN": "${{ secrets.GITHUB_TOKEN }}"}, "run": "true"})
}

test_plan_com_saida_no_log_falha if {
	falha_com(com_passo("validar", {"run": "terraform plan -out=tfplan"}), "terraform_sem_saida")
}

test_plan_sem_arquivo_falha if {
	falha_com(com_passo("validar", {"run": "terraform plan > /dev/null"}), "terraform_sem_saida")
}

test_plan_redirecionado_passa if {
	count(deny) == 0 with input as com_passo("validar", {"run": "terraform plan -input=false -out=tfplan > /dev/null"})
}

test_apply_com_saida_no_log_falha if {
	falha_com(com_passo("validar", {"run": "terraform apply tfplan"}), "terraform_sem_saida")
}

test_apply_redirecionado_passa if {
	count(deny) == 0 with input as com_passo("validar", {"run": "terraform apply -input=false tfplan > /dev/null"})
}

test_resumo_do_plano_por_jq_passa if {
	count(deny) == 0 with input as com_passo("validar", {"run": "terraform show -json tfplan | jq -r '.resource_changes[].change.actions | join(\",\")' | sort | uniq -c"})
}

test_login_de_plan_fora_de_environment_passa if {
	count(deny) == 0 with input as com_passo("validar", {"uses": "azure/login@a641126d1b8aa4d1fa005f4f92df94a3a4c4c906", "with": {"client-id": "${{ secrets.AZURE_CLIENT_ID_PLAN }}", "tenant-id": "${{ secrets.AZURE_TENANT_ID }}", "subscription-id": "${{ secrets.AZURE_SUBSCRIPTION_ID }}"}})
}

test_login_de_apply_fora_de_environment_falha if {
	falha_com(com_passo("validar", {"uses": "azure/login@a641126d1b8aa4d1fa005f4f92df94a3a4c4c906", "with": {"client-id": "${{ secrets.AZURE_CLIENT_ID_APPLY }}"}}), "segredo_so_em_environment")
}

com_pr := json.patch(valido, [{"op": "add", "path": "/on/pull_request", "value": {"branches": ["main"]}}])

test_runner_proprio_em_pr_sem_guarda_falha if {
	entrada := json.patch(com_pr, [{"op": "replace", "path": "/jobs/validar/runs-on", "value": ["self-hosted", "xyz-plataforma"]}])
	falha_com(entrada, "runner_proprio_so_do_repositorio")
}

test_runner_proprio_em_pr_com_guarda_passa if {
	entrada := json.patch(com_pr, [
		{"op": "replace", "path": "/jobs/validar/runs-on", "value": ["self-hosted", "xyz-plataforma"]},
		{"op": "add", "path": "/jobs/validar/if", "value": "github.event.pull_request.head.repo.full_name == github.repository"},
	])
	count(deny) == 0 with input as entrada
}

test_runner_proprio_so_em_push_passa if {
	entrada := json.patch(valido, [{"op": "replace", "path": "/jobs/validar/runs-on", "value": "xyz-plataforma"}])
	count(deny) == 0 with input as entrada
}
