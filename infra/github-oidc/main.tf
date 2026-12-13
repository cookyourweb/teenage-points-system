# Proveedor OIDC de GitHub: AWS confía en los tokens que firma GitHub Actions.
# Sin thumbprint_list: para GitHub, AWS valida con sus propias CA raíz.
resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

locals {
  # Política de confianza: quién puede asumir el rol. StringEquals (sin comodines)
  # fija este repo y ramas exactas; un fork o un PR de otra rama no entra.
  confianza = {
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRoleWithWebIdentity"
      Principal = { Federated = aws_iam_openid_connect_provider.github.arn }
      Condition = {
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
          "token.actions.githubusercontent.com:sub" = [
            for rama in var.ramas_permitidas : "repo:${var.repo}:ref:refs/heads/${rama}"
          ]
        }
      }
    }]
  }
}

# El rol, sin permisos todavía: sts:GetCallerIdentity no necesita ninguno.
# Los permisos se suman por paso (ECR, Lambda...) con mínimo privilegio.
resource "aws_iam_role" "github_actions" {
  name                 = "github-actions-teenage-points"
  description          = "Lo asume GitHub Actions por OIDC, sin claves guardadas"
  assume_role_policy   = jsonencode(local.confianza)
  max_session_duration = 3600
}
