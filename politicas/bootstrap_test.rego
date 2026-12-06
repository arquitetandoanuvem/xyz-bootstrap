package main

import rego.v1

variaveis(ips) := {
	"github_owner": {"value": {"nome": "empresa-xyz", "id": 1000}},
	"repositorios": {"value": {
		"bootstrap": {"nome": "xyz-bootstrap", "id": 101},
		"landing_zones": {"nome": "xyz-landing-zones", "id": 102},
		"lz_aplicacao": {"nome": "xyz-lz-aplicacao", "id": 103},
		"aplicacao": {"nome": "xyz-aplicacao", "id": 104},
	}},
	"ips_administracao": {"value": ips},
}

mudanca(tipo, nome, indice, depois) := {
	"address": sprintf("%s.%s[%q]", [tipo, nome, indice]),
	"type": tipo,
	"name": nome,
	"index": indice,
	"change": {"actions": ["create"], "after": depois},
}

recurso(tipo, nome, depois) := {
	"address": sprintf("%s.%s", [tipo, nome]),
	"type": tipo,
	"name": nome,
	"change": {"actions": ["create"], "after": depois},
}

sub := "/subscriptions/00000000-0000-0000-0000-000000000000"

condicao := concat(" ", [
	"((!(ActionMatches{'Microsoft.Authorization/roleAssignments/write'})) OR (@Request[Microsoft.Authorization/roleAssignments:RoleDefinitionId] ForAnyOfAllValues:GuidNotEquals {8e3af657-a8ff-443c-a75c-2fe8c4bcb635, 18d7d88d-d35e-4fb5-a5c3-7773c20a72d9, f58310d9-a9f6-439a-9e8d-f62e7b41a168}))",
	"AND ((!(ActionMatches{'Microsoft.Authorization/roleAssignments/delete'})) OR (@Resource[Microsoft.Authorization/roleAssignments:RoleDefinitionId] ForAnyOfAllValues:GuidNotEquals {8e3af657-a8ff-443c-a75c-2fe8c4bcb635, 18d7d88d-d35e-4fb5-a5c3-7773c20a72d9, f58310d9-a9f6-439a-9e8d-f62e7b41a168}))",
])

base := [
	mudanca("azurerm_federated_identity_credential", "github", "lz-plan/pull_request", {"subject": "repo:empresa-xyz@1000/xyz-landing-zones@102:pull_request"}),
	mudanca("azurerm_federated_identity_credential", "github", "lz-plan/ref:refs/heads/main", {"subject": "repo:empresa-xyz@1000/xyz-landing-zones@102:ref:refs/heads/main"}),
	mudanca("azurerm_federated_identity_credential", "github", "app-release/environment:release", {"subject": "repo:empresa-xyz@1000/xyz-aplicacao@104:environment:release"}),
	mudanca("azurerm_role_assignment", "conta", "lz-plan/leitura", {"role_definition_name": "Reader", "scope": sub}),
	mudanca("azurerm_role_assignment", "conta", "lz-plan/estado", {"role_definition_name": "Storage Blob Data Contributor"}),
	mudanca("azurerm_role_assignment", "conta", "lz-apply/rbac", {"role_definition_name": "Role Based Access Control Administrator", "scope": sub, "condition": condicao}),
	mudanca("azurerm_role_assignment", "conta", "runner-imagem/importacao", {"role_definition_name": null}),
	recurso("azurerm_role_definition", "importar_imagens", {"name": "xyz-acr-importar-imagens", "permissions": [{"actions": ["Microsoft.ContainerRegistry/registries/read", "Microsoft.ContainerRegistry/registries/importImage/action"]}]}),
	recurso("azurerm_storage_account", "estado", {"location": "brazilsouth", "public_network_access_enabled": false}),
	recurso("azurerm_key_vault", "cicd", {"location": "brazilsouth", "public_network_access_enabled": false}),
	recurso("azurerm_container_registry", "cicd", {"location": "brazilsouth", "public_network_access_enabled": false}),
	recurso("azurerm_private_dns_zone", "provisoria", {"name": "privatelink.azurecr.io"}),
]

plano(mudancas, ips) := {"variables": variaveis(ips), "resource_changes": mudancas}

substitui(lista, endereco, novo) := array.concat([m | some m in lista; m.address != endereco], [novo])

test_plano_valido_passa if {
	count(deny) == 0 with input as plano(base, [])
}

test_plano_valido_com_ip_de_administracao_passa if {
	mudancas := array.concat(
		[m | some m in base; not m.type in {"azurerm_storage_account", "azurerm_key_vault", "azurerm_container_registry"}],
		[
			recurso("azurerm_storage_account", "estado", {"location": "brazilsouth", "public_network_access_enabled": true}),
			recurso("azurerm_key_vault", "cicd", {"location": "brazilsouth", "public_network_access_enabled": true}),
			recurso("azurerm_container_registry", "cicd", {"location": "brazilsouth", "public_network_access_enabled": true}),
		],
	)
	count(deny) == 0 with input as plano(mudancas, ["203.0.113.10"])
}

test_plan_com_papel_de_escrita_falha if {
	m := array.concat(base, [mudanca("azurerm_role_assignment", "conta", "lz-plan/escrita", {"role_definition_name": "Contributor", "scope": sub})])
	some msg in deny with input as plano(m, [])
	startswith(msg, "plan_sem_escrita")
}

test_plan_no_container_de_outro_repositorio_falha if {
	m := array.concat(base, [mudanca("azurerm_role_assignment", "conta", "lz-plan/outro", {"role_definition_name": "Storage Blob Data Contributor", "scope": sprintf("%s/resourceGroups/rg/providers/Microsoft.Storage/storageAccounts/st/blobServices/default/containers/tfstate-lz-aplicacao", [sub])})])
	some msg in deny with input as plano(m, [])
	startswith(msg, "plan_sem_escrita")
}

test_plan_no_proprio_container_passa if {
	m := array.concat(base, [mudanca("azurerm_role_assignment", "conta", "lz-plan/estado2", {"role_definition_name": "Storage Blob Data Contributor", "scope": sprintf("%s/resourceGroups/rg/providers/Microsoft.Storage/storageAccounts/st/blobServices/default/containers/tfstate-landing-zones", [sub])})])
	count(deny) == 0 with input as plano(m, [])
}

test_conta_com_dois_repositorios_falha if {
	m := array.concat(base, [mudanca("azurerm_federated_identity_credential", "github", "lz-plan/intruso", {"subject": "repo:empresa-xyz@1000/xyz-lz-aplicacao@103:pull_request"})])
	some msg in deny with input as plano(m, [])
	startswith(msg, "conta_de_um_so_repositorio")
}

test_conta_no_repositorio_errado_falha if {
	m := substitui(base, "azurerm_federated_identity_credential.github[\"app-release/environment:release\"]", mudanca("azurerm_federated_identity_credential", "github", "app-release/environment:release", {"subject": "repo:empresa-xyz@1000/xyz-landing-zones@102:environment:release"}))
	some msg in deny with input as plano(m, [])
	startswith(msg, "conta_de_um_so_repositorio")
}

test_subject_no_formato_antigo_falha if {
	m := substitui(base, "azurerm_federated_identity_credential.github[\"lz-plan/pull_request\"]", mudanca("azurerm_federated_identity_credential", "github", "lz-plan/pull_request", {"subject": "repo:empresa-xyz/xyz-landing-zones:pull_request"}))
	some msg in deny with input as plano(m, [])
	startswith(msg, "conta_de_um_so_repositorio")
}

test_importacao_com_papel_embutido_falha if {
	m := array.concat(base, [mudanca("azurerm_role_assignment", "conta", "runner-imagem/push", {"role_definition_name": "AcrPush"})])
	some msg in deny with input as plano(m, [])
	startswith(msg, "importacao_so_importa")
}

test_importacao_com_papel_no_bootstrap_para_outro_repositorio_falha if {
	m := array.concat(base, [mudanca("azurerm_role_assignment", "conta", "app-release/importacao", {"role_definition_name": null})])
	some msg in deny with input as plano(m, [])
	startswith(msg, "importacao_so_importa")
}

test_papel_de_importacao_ampliado_falha if {
	m := substitui(base, "azurerm_role_definition.importar_imagens", recurso("azurerm_role_definition", "importar_imagens", {"name": "xyz-acr-importar-imagens", "permissions": [{"actions": ["Microsoft.ContainerRegistry/registries/read", "Microsoft.ContainerRegistry/registries/importImage/action", "Microsoft.ContainerRegistry/registries/push/write"]}]}))
	some msg in deny with input as plano(m, [])
	startswith(msg, "importacao_so_importa")
}

test_rede_publica_sem_ip_falha if {
	m := substitui(base, "azurerm_key_vault.cicd", recurso("azurerm_key_vault", "cicd", {"location": "brazilsouth", "public_network_access_enabled": true}))
	some msg in deny with input as plano(m, [])
	startswith(msg, "rede_publica_desligada")
}

test_regiao_fora_falha if {
	m := substitui(base, "azurerm_storage_account.estado", recurso("azurerm_storage_account", "estado", {"location": "eastus", "public_network_access_enabled": false}))
	some msg in deny with input as plano(m, [])
	startswith(msg, "regiao_permitida")
}

test_regiao_com_nome_de_exibicao_passa if {
	m := substitui(base, "azurerm_storage_account.estado", recurso("azurerm_storage_account", "estado", {"location": "Brazil South", "public_network_access_enabled": false}))
	count(deny) == 0 with input as plano(m, [])
}

test_owner_falha if {
	m := array.concat(base, [recurso("azurerm_role_assignment", "extra", {"role_definition_name": "Owner", "scope": sub})])
	some msg in deny with input as plano(m, [])
	startswith(msg, "sem_papel_privilegiado")
}

test_owner_por_id_falha if {
	m := array.concat(base, [recurso("azurerm_role_assignment", "extra", {"role_definition_id": sprintf("%s/providers/Microsoft.Authorization/roleDefinitions/18d7d88d-d35e-4fb5-a5c3-7773c20a72d9", [sub]), "scope": sub})])
	some msg in deny with input as plano(m, [])
	startswith(msg, "sem_papel_privilegiado")
}

test_rbac_sem_condicao_falha if {
	m := substitui(base, "azurerm_role_assignment.conta[\"lz-apply/rbac\"]", mudanca("azurerm_role_assignment", "conta", "lz-apply/rbac", {"role_definition_name": "Role Based Access Control Administrator", "scope": sub}))
	some msg in deny with input as plano(m, [])
	startswith(msg, "rbac_com_condicao")
}

test_destruicao_nao_e_avaliada if {
	apagado := {"address": "azurerm_role_assignment.antigo", "type": "azurerm_role_assignment", "name": "antigo", "change": {"actions": ["delete"], "after": null}}
	count(deny) == 0 with input as plano(array.concat(base, [apagado]), [])
}

test_ids_grandes_lidos_como_decimal_passam if {
	variaveis_grandes := {
		"github_owner": {"value": {"nome": "empresa-xyz", "id": 364643294.0}},
		"repositorios": {"value": {"landing_zones": {"nome": "xyz-landing-zones", "id": 1484877487.0}}},
		"ips_administracao": {"value": []},
	}
	m := [mudanca("azurerm_federated_identity_credential", "github", "lz-plan/pull_request", {"subject": "repo:empresa-xyz@364643294/xyz-landing-zones@1484877487:pull_request"})]
	count(deny) == 0 with input as {"variables": variaveis_grandes, "resource_changes": m}
}
