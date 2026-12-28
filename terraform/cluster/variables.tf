variable "cluster_name" {
  type    = string
  default = "oficina-academy"
}

variable "kubernetes_version" {
  description = "Confirmar disponibilidade e suporte padrao na regiao antes do apply."
  type        = string
  default     = "1.35"
}

variable "vpc_id" {
  description = "VPC descoberta na conta de destino pela pipeline."
  type        = string
}

variable "subnet_ids" {
  description = "Sub-redes publicas existentes da mesma VPC, em pelo menos duas AZs, com rota para Internet Gateway e IPv4 publico automatico."
  type        = set(string)
  validation {
    condition     = length(var.subnet_ids) >= 2
    error_message = "Informe pelo menos duas sub-redes."
  }
}

variable "cluster_role_name" {
  type = string
}

variable "node_role_name" {
  type = string
}

variable "admin_cidrs" {
  description = "IPs administrativos opcionais. Vazio desativa o endpoint publico fora da execucao da pipeline."
  type        = set(string)
  default     = []
  validation {
    condition     = alltrue([for cidr in var.admin_cidrs : can(cidrnetmask(cidr)) && cidr != "0.0.0.0/0"])
    error_message = "Informe CIDRs IPv4 restritos; nao use 0.0.0.0/0."
  }
}

variable "node_count" {
  description = "Maquinas do cluster. Duas comportam homologacao e producao; uma economiza creditos."
  type        = number
  default     = 2
  validation {
    condition     = contains([1, 2], var.node_count)
    error_message = "Use 1 ou 2 maquinas, o limite definido na ADR-004."
  }
}

variable "ecr_repository" {
  type    = string
  default = "oficina-mecanica"
}
