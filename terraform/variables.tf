variable "subscription_id" {
  type = string
}

variable "location" {
  type    = string
  default = "brazilsouth"

  validation {
    condition     = var.location == "brazilsouth"
    error_message = "Somente brazilsouth."
  }
}

variable "github_owner" {
  type = object({
    nome = string
    id   = number
  })
}

variable "repositorios" {
  type = map(object({
    nome = string
    id   = number
  }))

  validation {
    condition     = toset(keys(var.repositorios)) == toset(["bootstrap", "landing_zones", "lz_aplicacao", "aplicacao"])
    error_message = "Chaves obrigatórias: bootstrap, landing_zones, lz_aplicacao e aplicacao."
  }
}

variable "ips_administracao" {
  type    = list(string)
  default = []
}

variable "runner_imagem_tag" {
  type    = string
  default = null
}

variable "runner_rotulo" {
  type    = string
  default = "xyz-plataforma"
}

variable "runner_repositorios" {
  type    = set(string)
  default = ["landing_zones", "lz_aplicacao"]

  validation {
    condition     = length(setsubtract(var.runner_repositorios, ["landing_zones", "lz_aplicacao"])) == 0
    error_message = "O runner atende somente landing_zones e lz_aplicacao."
  }
}

variable "github_app" {
  type = object({
    app_id          = string
    installation_id = string
  })
}

variable "github_app_chave_privada" {
  type      = string
  sensitive = true
  ephemeral = true
}

variable "github_app_chave_versao" {
  type    = number
  default = 1
}

variable "provedores_de_recursos" {
  type = set(string)
  default = [
    "Microsoft.AlertsManagement",
    "Microsoft.App",
    "Microsoft.Cdn",
    "Microsoft.Consumption",
    "Microsoft.ContainerRegistry",
    "Microsoft.ContainerService",
    "Microsoft.CostManagement",
    "Microsoft.DBforPostgreSQL",
    "Microsoft.Devices",
    "Microsoft.Insights",
    "Microsoft.KeyVault",
    "Microsoft.KubernetesConfiguration",
    "Microsoft.ManagedIdentity",
    "Microsoft.Network",
    "Microsoft.OperationalInsights",
    "Microsoft.PolicyInsights",
    "Microsoft.Security",
    "Microsoft.Storage",
  ]
}

variable "dns_no_hub" {
  type    = bool
  default = false
}

variable "tags" {
  type = map(string)
  default = {
    LandingZone = "plataforma"
    CostCenter  = "Plataforma-Cloud"
    Owner       = "time-plataforma"
    DataClass   = "Interno"
    Environment = "prod"
    ManagedBy   = "terraform-bootstrap"
  }

  validation {
    condition     = length(setsubtract(["LandingZone", "CostCenter", "Owner", "DataClass", "Environment"], keys(var.tags))) == 0
    error_message = "Tags obrigatórias: LandingZone, CostCenter, Owner, DataClass e Environment."
  }
}
<<<<<<< HEAD

variable "key_vault_protegido" {
  type    = bool
  default = false
}

variable "key_vault_geracao" {
  type    = number
  default = 1

  validation {
    condition     = var.key_vault_geracao >= 1 && var.key_vault_geracao <= 99 && floor(var.key_vault_geracao) == var.key_vault_geracao
    error_message = "Geração entre 1 e 99."
  }
}
=======
>>>>>>> 3576dde3b4799b48b80cc7bfd0b854521d070317
