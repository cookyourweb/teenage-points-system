output "rol_arn" {
  description = "Va en el secret AWS_ROLE_ARN del repo (no en el código: lleva el Account ID)"
  value       = aws_iam_role.github_actions.arn
}
