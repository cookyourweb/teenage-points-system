# Tests del bucket del estado de Terraform.
# mock_provider: un AWS de mentira. No crea nada real ni necesita credenciales.
mock_provider "aws" {}

# --- Regresión: lo que ya funciona no se puede romper sin que salte un test ---

run "bloquea_todo_acceso_publico" {
  command = apply

  assert {
    condition = alltrue([
      aws_s3_bucket_public_access_block.estado.block_public_acls,
      aws_s3_bucket_public_access_block.estado.block_public_policy,
      aws_s3_bucket_public_access_block.estado.ignore_public_acls,
      aws_s3_bucket_public_access_block.estado.restrict_public_buckets,
    ])
    error_message = "El bucket del estado debe bloquear todo acceso público."
  }
}

run "versionado_activo" {
  command = apply

  assert {
    condition     = aws_s3_bucket_versioning.estado.versioning_configuration[0].status == "Enabled"
    error_message = "Sin versionado no se puede volver a un estado anterior."
  }
}

run "cifrado_sse_s3" {
  command = apply

  assert {
    condition     = one(one(aws_s3_bucket_server_side_encryption_configuration.estado.rule).apply_server_side_encryption_by_default).sse_algorithm == "AES256"
    error_message = "El estado debe ir cifrado con SSE-S3 (AES256)."
  }
}

# --- Requisito nuevo (TDD): solo se entra por HTTPS ---

run "rechaza_conexiones_sin_tls" {
  command = apply

  assert {
    condition = anytrue([
      for s in jsondecode(aws_s3_bucket_policy.estado.policy).Statement :
      s.Effect == "Deny" && try(s.Condition.Bool["aws:SecureTransport"], "") == "false"
    ])
    error_message = "La política del bucket debe denegar cualquier petición sin TLS (aws:SecureTransport = false)."
  }
}
