data "azuread_client_config" "atual" {}

resource "azuread_group" "perfil" {
  for_each = {
    seguranca  = "Empresa XYZ: perfil de segurança"
    aplicacao  = "Empresa XYZ: perfil de aplicação"
    plataforma = "Empresa XYZ: perfil de plataforma"
  }
  display_name            = "grp-xyz-${each.key}"
  description             = each.value
  security_enabled        = true
  mail_enabled            = false
  assignable_to_role      = false
  prevent_duplicate_names = true
  owners                  = [data.azuread_client_config.atual.object_id]

  lifecycle {
    prevent_destroy = true
  }
}
