output "nombre_bucket" {
  description = "Va en infra/backend.hcl (ignorado en git) para el backend S3"
  value       = aws_s3_bucket.estado.bucket
}
