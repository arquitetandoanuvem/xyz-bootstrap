mock_data "azuread_client_config" {
  defaults = {
    object_id = "22222222-2222-2222-2222-222222222222"
    tenant_id = "11111111-1111-1111-1111-111111111111"
  }
}

mock_resource "azuread_group" {
  defaults = {
    object_id = "66666666-6666-6666-6666-666666666666"
  }
}
