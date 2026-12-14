terraform {
  required_version = ">= 1.10"

  # Mismo bucket que bootstrap, otra clave: si este módulo se rompe, no toca el estado del bucket.
  backend "s3" {
    key          = "github-oidc/terraform.tfstate"
    region       = "eu-north-1"
    encrypt      = true
    use_lockfile = true
  }

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = var.region

  default_tags {
    tags = {
      proyecto   = "teenage-points"
      gestionado = "terraform"
      pieza      = "github-oidc"
    }
  }
}
