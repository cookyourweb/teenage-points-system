variable "region" {
  description = "Región de trabajo (IAM es global, pero el provider la pide)"
  type        = string
  default     = "eu-north-1"
}

variable "repo" {
  description = "Repo de GitHub (dueño/nombre) que puede asumir el rol"
  type        = string
  default     = "cookyourweb/teenage-points-system"
}

variable "ramas_permitidas" {
  description = "Ramas cuyo workflow puede asumir el rol"
  type        = list(string)
  default     = ["develop"]
}
