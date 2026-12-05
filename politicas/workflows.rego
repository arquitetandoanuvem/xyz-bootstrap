package workflows

import rego.v1

valor_on := object.get(input, "on", object.get(input, "true", {}))

gatilhos contains nome if {
	is_object(valor_on)
	some nome, _ in valor_on
}

gatilhos contains valor_on if is_string(valor_on)

gatilhos contains nome if {
	is_array(valor_on)
	some nome in valor_on
}

jobs := object.get(input, "jobs", {})

passos contains [id, passo] if {
	some id, job in jobs
	some passo in object.get(job, "steps", [])
}

usa(passo, acao) if startswith(object.get(passo, "uses", ""), sprintf("%s@", [acao]))

texto_run(passo) := object.get(passo, "run", "")

linhas_logicas(texto) := split(replace(texto, "\\\n", " "), "\n")

valores_de_env(passo) := [v | some v in object.get(passo, "env", {})]

valores_de_with(passo) := [v | some v in object.get(passo, "with", {}); is_string(v)]

depuracao := {"ACTIONS_STEP_DEBUG", "ACTIONS_RUNNER_DEBUG", "TF_LOG", "TF_LOG_CORE", "TF_LOG_PROVIDER"}

deny contains "permissoes_explicitas: o workflow precisa declarar permissions" if {
	not input.permissions
}

deny contains "permissoes_explicitas: o workflow não pode usar write-all" if {
	input.permissions == "write-all"
}

deny contains msg if {
	some id, job in jobs
	job.permissions == "write-all"
	msg := sprintf("permissoes_explicitas: o job %s não pode usar write-all", [id])
}

deny contains msg if {
	some [id, passo] in passos
	usa(passo, "actions/checkout")
	object.get(object.get(passo, "with", {}), "persist-credentials", true) != false
	msg := sprintf("checkout_sem_credenciais: o job %s precisa de persist-credentials: false", [id])
}

deny contains msg if {
	some [id, passo] in passos
	contains(texto_run(passo), "${{")
	msg := sprintf("sem_expressao_no_run: o job %s usa expressão dentro de run; passe o valor por env", [id])
}

deny contains msg if {
	some [id, passo] in passos
	regex.match(`(^|\n|;|&&)\s*set\s+-[a-wyz]*x`, texto_run(passo))
	msg := sprintf("sem_depuracao: o job %s liga o rastreamento do shell", [id])
}

deny contains msg if {
	some [id, passo] in passos
	some nome, _ in object.get(passo, "env", {})
	nome in depuracao
	msg := sprintf("sem_depuracao: o job %s define %s", [id, nome])
}

deny contains msg if {
	some nome, _ in object.get(input, "env", {})
	nome in depuracao
	msg := sprintf("sem_depuracao: o workflow define %s", [nome])
}

deny contains msg if {
	some id, job in jobs
	some nome, _ in object.get(job, "env", {})
	nome in depuracao
	msg := sprintf("sem_depuracao: o job %s define %s", [id, nome])
}

deny contains msg if {
	some [id, passo] in passos
	some linha in linhas_logicas(texto_run(passo))
	regex.match(`(^|[\s;&|(])az\s+[a-z]`, linha)
	not regex.match(`(--output|-o)\s+none`, linha)
	msg := sprintf("az_silencioso: o job %s chama az sem --output none: %s", [id, trim_space(linha)])
}

deny contains msg if {
	some [id, passo] in passos
	some linha in linhas_logicas(texto_run(passo))
	regex.match(`terraform\s+(show|output|state)\b`, linha)
	not regex.match(`terraform\s+show\s+-json\b[^|]*\|\s*jq\b`, linha)
	msg := sprintf("sem_estado_nos_logs: o job %s imprime plano ou estado do Terraform", [id])
}

deny contains msg if {
	some [id, passo] in passos
	regex.match(`\.tfstate\b`, texto_run(passo))
	msg := sprintf("sem_estado_nos_logs: o job %s lê o arquivo de estado", [id])
}

deny contains msg if {
	some [id, passo] in passos
	some linha in linhas_logicas(texto_run(passo))
	regex.match(`terraform\s+(-chdir=\S+\s+)?(plan|apply)\b`, linha)
	not regex.match(`>\s*\S`, linha)
	msg := sprintf("terraform_sem_saida: o job %s deixa a saída de plan ou apply no log; redirecione para um arquivo ou /dev/null", [id])
}

deny contains msg if {
	some [id, passo] in passos
	some linha in linhas_logicas(texto_run(passo))
	regex.match(`terraform\s+(-chdir=\S+\s+)?plan\b`, linha)
	not regex.match(`-out[= ]\S`, linha)
	msg := sprintf("terraform_sem_saida: o job %s roda plan sem -out", [id])
}

deny contains msg if {
	some [id, passo] in passos
	usa(passo, "actions/upload-artifact")
	regex.match(`tfplan|tfstate|\.plan\b|plano`, object.get(object.get(passo, "with", {}), "path", ""))
	msg := sprintf("sem_artefato_de_estado: o job %s publica plano ou estado como artefato", [id])
}

deny contains "sem_pull_request_target: o gatilho pull_request_target expõe segredos a código de terceiros" if {
	"pull_request_target" in gatilhos
}

segredos_de_leitura := {"GITHUB_TOKEN", "AZURE_TENANT_ID", "AZURE_SUBSCRIPTION_ID", "AZURE_CLIENT_ID_PLAN"}

usa_segredo(passo) if {
	some v in array.concat(valores_de_env(passo), valores_de_with(passo))
	some nome in regex.find_all_string_submatch_n(`secrets\.([A-Za-z0-9_]+)`, v, -1)
	not nome[1] in segredos_de_leitura
}

usa_segredo(passo) if {
	usa(passo, "azure/login")
	not regex.match(`^\$\{\{\s*secrets\.AZURE_CLIENT_ID_PLAN\s*\}\}$`, object.get(object.get(passo, "with", {}), "client-id", ""))
}

deny contains msg if {
	some [id, passo] in passos
	usa_segredo(passo)
	not jobs[id].environment
	msg := sprintf("segredo_so_em_environment: o job %s usa segredo ou login na Azure fora de um environment", [id])
}

rotulos(job) := {job["runs-on"]} if is_string(job["runs-on"])

rotulos(job) := {r | some r in job["runs-on"]} if is_array(job["runs-on"])

deny contains msg if {
	"pull_request" in gatilhos
	some id, job in jobs
	"xyz-plataforma" in rotulos(job)
	not contains(regex.replace(object.get(job, "if", ""), `\s+`, " "), "github.event.pull_request.head.repo.full_name == github.repository")
	msg := sprintf("runner_proprio_so_do_repositorio: o job %s roda PR de fork no runner próprio", [id])
}
