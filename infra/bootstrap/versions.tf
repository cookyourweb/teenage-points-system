# Bootstrap: crea el bucket donde vivirá el estado del resto de la infra.
# Su propio estado es local (problema del huevo y la gallina): se ignora en git.
terraform {
  required_version = ">= 1.10" # use_lockfile en el backend S3 llega en la 1.10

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
      pieza      = "estado-terraform"
    }
  }
}
