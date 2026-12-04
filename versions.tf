terraform {
  required_version = ">= 1.5"

  required_providers {
    illumio-core = {
      source  = "alexgoller/illumio-core"
      version = "~> 2.4"
    }
    time = {
      source  = "hashicorp/time"
      version = "~> 0.12"
    }
  }
}
