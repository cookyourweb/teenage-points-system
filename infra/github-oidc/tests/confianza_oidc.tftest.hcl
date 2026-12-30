# Tests de regresión de la confianza OIDC, con AWS simulado: sin red ni credenciales.
# Protegen lo que nunca tiene que pasar: que otro repo, otra rama o un comodín asuman el rol.

mock_provider "aws" {}

run "solo_este_repo_y_ramas_exactas" {
  command = apply

  assert {
    condition = alltrue([
      for s in local.confianza.Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"] :
      startswith(s, "repo:${var.repo}:ref:refs/heads/") && !strcontains(s, "*")
    ])
    error_message = "El sub tiene que fijar este repo y una rama exacta, sin comodines"
  }
}

run "sin_condiciones_con_comodin" {
  command = apply

  assert {
    condition     = !contains(keys(local.confianza.Statement[0].Condition), "StringLike")
    error_message = "StringLike permite comodines: la confianza solo usa StringEquals"
  }
}

run "audiencia_sts" {
  command = apply

  assert {
    condition     = local.confianza.Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:aud"] == "sts.amazonaws.com"
    error_message = "El token tiene que estar emitido para STS"
  }
}

run "solo_web_identity_desde_el_proveedor_oidc" {
  command = apply

  assert {
    condition     = local.confianza.Statement[0].Action == "sts:AssumeRoleWithWebIdentity" && local.confianza.Statement[0].Principal.Federated == aws_iam_openid_connect_provider.github.arn
    error_message = "El rol solo se asume con un token del proveedor OIDC de GitHub"
  }
}

run "sesion_de_una_hora" {
  command = apply

  assert {
    condition     = aws_iam_role.github_actions.max_session_duration == 3600
    error_message = "Las credenciales temporales duran como máximo una hora"
  }
}
