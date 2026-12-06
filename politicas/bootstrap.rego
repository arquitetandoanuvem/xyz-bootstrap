package main

import rego.v1

contas := {
	"lz-plan": {"repositorio": "landing_zones", "tipo": "plan"},
	"lz-apply": {"repositorio": "landing_zones", "tipo": "apply"},
	"app-plan": {"repositorio": "lz_aplicacao", "tipo": "plan"},
	"app-apply": {"repositorio": "lz_aplicacao", "tipo": "apply"},
	"runner-imagem": {"repositorio": "bootstrap", "tipo": "importacao"},
	"lz-imagens": {"repositorio": "landing_zones", "tipo": "importacao"},
	"app-release": {"repositorio": "aplicacao", "tipo": "importacao"},
}

containers := {
	"bootstrap": "tfstate-bootstrap",
	"landing_zones": "tfstate-landing-zones",
	"lz_aplicacao": "tfstate-lz-aplicacao",
}

papel_importacao := "xyz-acr-importar-imagens"

acoes_importacao := {
	"Microsoft.ContainerRegistry/registries/read",
	"Microsoft.ContainerRegistry/registries/importImage/action",
}

privilegiados := {
	"Owner": "8e3af657-a8ff-443c-a75c-2fe8c4bcb635",
	"User Access Administrator": "18d7d88d-d35e-4fb5-a5c3-7773c20a72d9",
	"Role Based Access Control Administrator": "f58310d9-a9f6-439a-9e8d-f62e7b41a168",
}

proibidos := {"Owner", "User Access Administrator"}

regioes := {"brazilsouth", "global"}

com_rede_restrita := {"azurerm_storage_account", "azurerm_key_vault", "azurerm_container_registry"}

mudancas contains m if {
	some m in input.resource_changes
	some acao in m.change.actions
	acao in {"create", "update"}
}

conta_de(m) := split(m.index, "/")[0]

prefixo(repositorio) := sprintf("repo:%s@%s/%s@%s:", [
	input.variables.github_owner.value.nome,
	format_int(input.variables.github_owner.value.id, 10),
	input.variables.repositorios.value[repositorio].nome,
	format_int(input.variables.repositorios.value[repositorio].id, 10),
])

atribuicoes_de_conta contains m if {
	some m in mudancas
	m.type == "azurerm_role_assignment"
	m.name == "conta"
}

papel(m) := m.change.after.role_definition_name if {
	is_string(m.change.after.role_definition_name)
} else := ""

deny contains msg if {
	some m in atribuicoes_de_conta
	contas[conta_de(m)].tipo == "plan"
	not papel(m) in {"Reader", "Storage Blob Data Contributor"}
	msg := sprintf("plan_sem_escrita: %s recebe %q", [m.address, papel(m)])
}

deny contains msg if {
	some m in atribuicoes_de_conta
	contas[conta_de(m)].tipo == "plan"
	papel(m) == "Reader"
	m.change.after.scope != sprintf("/subscriptions/%s", [split(m.change.after.scope, "/")[2]])
	msg := sprintf("plan_sem_escrita: %s com Reader fora da assinatura", [m.address])
}

deny contains msg if {
	some m in atribuicoes_de_conta
	conta := conta_de(m)
	contas[conta].tipo == "plan"
	papel(m) == "Storage Blob Data Contributor"
	is_string(m.change.after.scope)
	not endswith(m.change.after.scope, sprintf("/containers/%s", [containers[contas[conta].repositorio]]))
	msg := sprintf("plan_sem_escrita: %s escreve fora do container do seu repositório", [m.address])
}

deny contains msg if {
	some m in mudancas
	m.type == "azurerm_federated_identity_credential"
	conta := conta_de(m)
	not startswith(m.change.after.subject, prefixo(contas[conta].repositorio))
	msg := sprintf("conta_de_um_so_repositorio: %s com subject %q fora de %s", [m.address, m.change.after.subject, contas[conta].repositorio])
}

deny contains msg if {
	some m in mudancas
	m.type == "azurerm_federated_identity_credential"
	not contas[conta_de(m)]
	msg := sprintf("conta_de_um_so_repositorio: %s não pertence a uma conta conhecida", [m.address])
}

deny contains msg if {
	some m in atribuicoes_de_conta
	conta := conta_de(m)
	contas[conta].tipo == "importacao"
	conta != "runner-imagem"
	msg := sprintf("importacao_so_importa: %s recebe papel no bootstrap", [m.address])
}

deny contains msg if {
	some m in atribuicoes_de_conta
	contas[conta_de(m)].tipo == "importacao"
	papel(m) != ""
	msg := sprintf("importacao_so_importa: %s recebe o papel embutido %q", [m.address, papel(m)])
}

deny contains msg if {
	some m in mudancas
	m.type == "azurerm_role_definition"
	m.change.after.name == papel_importacao
	acoes := {a | some p in m.change.after.permissions; some a in p.actions}
	acoes != acoes_importacao
	msg := sprintf("importacao_so_importa: %s com ações %v", [m.address, acoes])
}

deny contains msg if {
	count(input.variables.ips_administracao.value) == 0
	some m in mudancas
	m.type in com_rede_restrita
	m.change.after.public_network_access_enabled != false
	msg := sprintf("rede_publica_desligada: %s com rede pública sem ips_administracao", [m.address])
}

deny contains msg if {
	some m in mudancas
	is_string(m.change.after.location)
	not lower(replace(m.change.after.location, " ", "")) in regioes
	msg := sprintf("regiao_permitida: %s em %s", [m.address, m.change.after.location])
}

deny contains msg if {
	some m in mudancas
	m.type == "azurerm_role_assignment"
	papel(m) in proibidos
	msg := sprintf("sem_papel_privilegiado: %s atribui %s", [m.address, papel(m)])
}

deny contains msg if {
	some m in mudancas
	m.type == "azurerm_role_assignment"
	is_string(m.change.after.role_definition_id)
	some nome in proibidos
	endswith(lower(m.change.after.role_definition_id), privilegiados[nome])
	msg := sprintf("sem_papel_privilegiado: %s atribui %s", [m.address, nome])
}

deny contains msg if {
	some m in mudancas
	m.type == "azurerm_role_assignment"
	papel(m) == "Role Based Access Control Administrator"
	some nome, guid in privilegiados
	count(regex.find_n(guid, object.get(m.change.after, "condition", ""), -1)) < 2
	msg := sprintf("rbac_com_condicao: %s pode atribuir ou remover %s", [m.address, nome])
}
