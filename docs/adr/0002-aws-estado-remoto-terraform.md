# ADR 0002 — El estado de Terraform vive en S3 con candado nativo

- **Estado:** aceptada · 12-dic-2026
- **Paso:** B. Código en `infra/bootstrap/`.

## Contexto

Terraform guarda en un fichero de **estado** lo que ya existe en AWS. Hoy
trabajo desde dos Mac, y en el paso C también desplegará GitHub Actions. Si el
estado vive en un solo portátil, los demás no saben qué hay en AWS: pueden
duplicar recursos o romperlos. El repo es público: ni el estado ni el ID de la
cuenta pueden acabar en git.

## Decisión

1. **Un bucket S3 solo para el estado**, en eu-north-1, creado con Terraform desde
   `infra/bootstrap/`:
   - versionado;
   - cifrado SSE-S3 (AES256);
   - bloqueo de acceso público ×4;
   - las versiones viejas se borran a los 90 días;
   - `prevent_destroy`.
2. **Bootstrap en dos tiempos.** Primero se crea el bucket con estado local.
   Después ese estado **se muda al propio bucket** con
   `terraform init -migrate-state` (clave `bootstrap/terraform.tfstate`).
3. **Candado con `use_lockfile = true`**, el bloqueo nativo de S3 (Terraform ≥ 1.10).
   No usamos DynamoDB.
4. **El nombre del bucket lleva un sufijo aleatorio** (`bucket_prefix`) y va en
   `backend.hcl`, que está ignorado en git. En el repo solo está
   `backend.hcl.example`.
5. **Credenciales locales con `aws login`.** Son temporales y salen de la sesión
   de la consola, sin *access keys*.
6. **Siempre se aplica un plan guardado** (`plan -out` y después `apply <fichero>`).

## Por qué

- **DynamoDB ya no hace falta**: el lockfile de S3 cumple la misma función con
  una pieza menos.
- **SSE-S3 y no KMS**: sale gratis, y una clave KMS cuesta 1 $/mes. Con un tope
  de 5 $/mes eso es el 20 % del presupuesto.
- **El sufijo aleatorio**: el nombre de un bucket es único en todo S3, y meter
  ahí el ID de la cuenta lo publicaría en el repo.
- **`aws configure sso` no sirve en esta cuenta**: es un *proyecto* y el portal
  responde «User not authorized for this Identity Center instance».
  `aws login` reutiliza la sesión de la consola.

## Consecuencias

- ✅ Después de la mudanza, `terraform plan` dice «No changes» y el estado está
  en `s3://…/bootstrap/terraform.tfstate`.
- Toda la infraestructura que venga después (pasos C, D y E) usa este bucket con
  su propia clave, desde el primer día.
- Para trabajar en otro Mac hace falta crear `backend.hcl` a partir del
  ejemplo y ejecutar `aws login`.
- Queda en el Mac una copia local, ignorada en git:
  `infra/bootstrap/terraform.tfstate.backup`.
