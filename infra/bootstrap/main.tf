# Bucket del estado de Terraform.
# El nombre lleva un sufijo aleatorio (bucket_prefix): así es único en todo S3
# sin poner el ID de la cuenta en el repo.
resource "aws_s3_bucket" "estado" {
  bucket_prefix = "teenage-points-tfstate-"

  lifecycle {
    prevent_destroy = true # borrar el estado por error = perder la memoria de la infra
  }
}

# Versionado: cada escritura guarda la versión anterior, para volver atrás.
resource "aws_s3_bucket_versioning" "estado" {
  bucket = aws_s3_bucket.estado.id

  versioning_configuration {
    status = "Enabled"
  }
}

# Cifrado en reposo con claves de S3 (SSE-S3): gratis, a diferencia de KMS.
resource "aws_s3_bucket_server_side_encryption_configuration" "estado" {
  bucket = aws_s3_bucket.estado.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# Nadie de fuera: se bloquea cualquier acceso público.
resource "aws_s3_bucket_public_access_block" "estado" {
  bucket = aws_s3_bucket.estado.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Las versiones viejas se borran a los 90 días, para que el coste no crezca.
resource "aws_s3_bucket_lifecycle_configuration" "estado" {
  bucket = aws_s3_bucket.estado.id

  rule {
    id     = "borrar-versiones-viejas"
    status = "Enabled"

    filter {}

    noncurrent_version_expiration {
      noncurrent_days = 90
    }
  }

  depends_on = [aws_s3_bucket_versioning.estado]
}

# Solo HTTPS: cualquier petición sin TLS se deniega.
resource "aws_s3_bucket_policy" "estado" {
  bucket = aws_s3_bucket.estado.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "SoloTLS"
      Effect    = "Deny"
      Principal = "*"
      Action    = "s3:*"
      Resource  = [aws_s3_bucket.estado.arn, "${aws_s3_bucket.estado.arn}/*"]
      Condition = { Bool = { "aws:SecureTransport" = "false" } }
    }]
  })

  depends_on = [aws_s3_bucket_public_access_block.estado]
}
