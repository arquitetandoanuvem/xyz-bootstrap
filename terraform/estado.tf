resource "azurerm_storage_account" "estado" {
  #checkov:skip=CKV_AZURE_33:conta sem filas
  #checkov:skip=CKV2_AZURE_1:chave gerenciada pela Microsoft
  name                            = "stxyztfstatebrs${local.sufixo}"
  resource_group_name             = azurerm_resource_group.bootstrap.name
  location                        = azurerm_resource_group.bootstrap.location
  account_tier                    = "Standard"
  account_replication_type        = "GZRS"
  min_tls_version                 = "TLS1_2"
  shared_access_key_enabled       = false
  default_to_oauth_authentication = true
  allow_nested_items_to_be_public = false
  public_network_access_enabled   = local.rede_publica
  tags                            = var.tags

  network_rules {
    default_action = "Deny"
    ip_rules       = var.ips_administracao
    bypass         = ["AzureServices"]
  }

  blob_properties {
    versioning_enabled = true

    delete_retention_policy {
      days = 30
    }

    container_delete_retention_policy {
      days = 30
    }
  }

  lifecycle {
    prevent_destroy = true
  }
}

resource "azurerm_storage_container" "tfstate" {
  #checkov:skip=CKV2_AZURE_21:logs do blob enviados ao workspace central na LZ de segurança
  for_each              = local.containers
  name                  = each.value
  storage_account_id    = azurerm_storage_account.estado.id
  container_access_type = "private"

  lifecycle {
    prevent_destroy = true
  }
}

resource "azurerm_management_lock" "estado" {
  name       = "nao-excluir-estado"
  scope      = azurerm_storage_account.estado.id
  lock_level = "CanNotDelete"
}

resource "azurerm_storage_management_policy" "planos" {
  storage_account_id = azurerm_storage_account.estado.id

  rule {
    name    = "planos-expiram"
    enabled = true

    filters {
      prefix_match = ["tfstate-landing-zones/planos/", "tfstate-lz-aplicacao/planos/"]
      blob_types   = ["blockBlob"]
    }

    actions {
      base_blob {
        delete_after_days_since_modification_greater_than = 7
      }

      version {
        delete_after_days_since_creation = 7
      }
    }
  }
}
