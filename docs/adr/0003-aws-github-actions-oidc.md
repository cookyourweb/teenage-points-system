# ADR 0003 — GitHub Actions entra en AWS por OIDC, sin claves guardadas

- **Estado:** aceptada · 13-dic-2026
- **Paso:** C. Código en `infra/github-oidc/` y `.github/workflows/aws-oidc.yml`.

## Contexto

Los pasos D y E despliegan desde GitHub Actions, así que Actions necesita entrar
en AWS. La forma clásica es una *access key* de un usuario IAM guardada en los
secrets del repo. Esa clave no caduca nunca: si se filtra (en un log, un fork o
un secret mal copiado), cualquiera entra hasta que alguien la revoque. El repo
es público.

## Decisión

1. **Proveedor OIDC de GitHub en IAM** (`token.actions.githubusercontent.com`,
   audiencia `sts.amazonaws.com`). Sin `thumbprint_list`: para GitHub, AWS valida
   el certificado con sus propias CA raíz.
2. **Un rol, `github-actions-teenage-points`**, que solo se asume con
   `sts:AssumeRoleWithWebIdentity`. La confianza usa **`StringEquals`** sobre
   `sub = repo:cookyourweb/teenage-points-system:ref:refs/heads/develop`:
   este repo y esta rama, sin comodines.
3. **Sesiones de una hora como máximo** y **ningún permiso todavía**:
   `sts:GetCallerIdentity` no necesita ninguno. Cada paso suma solo lo que usa.
4. **El ARN del rol va en el secret `AWS_ROLE_ARN`**, cargado con
   `terraform output -raw rol_arn | gh secret set AWS_ROLE_ARN`. No es una
   credencial, pero lleva el Account ID, y así no aparece en el repo y queda
   enmascarado en los logs.
5. **Módulo propio con su clave de estado** (`github-oidc/terraform.tfstate`) en
   el bucket del paso B: si este módulo se rompe, no toca el bucket.
6. **Tests de regresión con `terraform test` y AWS simulado** (5 casos): solo
   este repo y ramas exactas, ningún `StringLike`, audiencia STS, solo web
   identity desde el proveedor OIDC, y sesiones de una hora. Corren en el job
   `infra` del CI, que ahora recorre todos los módulos sin cambiar el nombre del
   check obligatorio.

## Por qué

- **OIDC frente a access keys**: la credencial dura una hora y nace en cada
  corrida. No hay nada guardado que filtrar ni que rotar.
- **`StringEquals` y no `StringLike` con `repo:...:*`**: con el comodín, el rol lo
  podría asumir cualquier rama, PR o *environment* del repo. Es el error clásico
  de las guías copiadas.
- **El workflow no corre en `pull_request`**: el token de un PR trae otro `sub`
  (`repo:...:pull_request`), y AWS lo rechaza. Cuando haga falta «plan en el PR»
  se sumará un `sub` explícito, con un rol de solo lectura.
- **Política en `jsonencode` y no en `data.aws_iam_policy_document`**: con
  `mock_provider` el *data source* devuelve un JSON inventado, y el test no
  podría inspeccionar la política real.

## Consecuencias

- ✅ TDD: los tests fallaron en rojo por aserción (2 de 5) contra una primera
  versión con comodín. Después pasaron a verde (5/5). Con la mutación
  `ramas_permitidas=["*"]`, el test de ramas exactas falla.
- ✅ `apply` del plan guardado: 2 recursos creados. AWS devuelve la condición
  con `StringEquals` y la rama `develop`, y el rol tiene 0 políticas.
- Pendiente de medir: la primera corrida del workflow en `develop`, después del
  merge.
- El coste es 0 €: IAM y OIDC no se cobran.
