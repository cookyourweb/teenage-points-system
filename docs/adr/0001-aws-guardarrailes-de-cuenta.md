# ADR 0001 — Guardarraíles de la cuenta de AWS antes de crear nada

- **Estado:** aceptada · 12-dic-2026
- **Paso:** A (cerrar la fase 1). Contexto en `docs/AWS-JUSTIFICACION.md`.

## Contexto

La cuenta está en el **plan gratuito** y tiene 100 $ de créditos. El tope que me
pongo es de **5 $/mes**. Antes de crear el primer recurso que cueste dinero
necesito tres cosas: saber cuánto gasto, no depender del usuario raíz y que la
identidad dueña no se pueda robar solo con una contraseña.

La cuenta es un **proyecto** de la nueva experiencia de AWS (`settings.aws.com`),
dentro de una AWS Organization. No existe un usuario raíz clásico al que se
pueda entrar: la identidad dueña es un **AWS Builder ID**, que inicia sesión
con Google.

## Decisión

1. **Trabajo diario con IAM Identity Center** (portal de acceso y un rol), nunca
   con la identidad dueña. Comprobado con `aws sts get-caller-identity`:
   devuelve `assumed-role/...`.
2. **AWS Budgets** `teenage-points-5usd`: coste mensual de 5 $, con avisos por
   correo al **20 % (1 $)** y al **80 % (4 $)** del gasto **real**. Lo creé por
   CLI desde CloudShell.
3. **El presupuesto excluye los créditos y los reembolsos**
   (`CostTypes.IncludeCredit=false`, `IncludeRefund=false`).
4. **MFA TOTP** en el Builder ID dueño. La cuenta de Google con la que inicia
   sesión ya tenía la verificación en dos pasos activada.
5. **No usar los «Spend Limits»** de los proyectos.

## Por qué

- **Budgets avisa, no frena el gasto.** Es la primera alarma, no la única.
  La barrera dura es el plan gratuito: no se pulsa nunca «Plan de
  actualización».
- **Por defecto, Budgets resta los créditos** (`IncludeCredit=true`). En una
  cuenta con créditos el gasto neto se queda en 0 $ y los avisos **no saltan
  nunca**. Lo comprobé con `describe-budget`: devolvía `true` y lo cambié a
  `false`.
- **Los Spend Limits sí pausan los recursos**, pero solo existen en el plan de
  pago y el mínimo es de 20 $. Activarlos obliga a perder el plan gratuito.
- **TOTP en el móvil y no passkey**: funciona desde cualquier ordenador, y una
  passkey queda atada al dispositivo donde se crea.

## Consecuencias

- Si algo consume créditos por encima de 1 $ en el mes, llega un correo.
- Antes del paso B (estado remoto de Terraform) no queda ningún recurso de pago
  sin alarma.
- Deuda pendiente: el Builder ID del día a día también debería tener MFA
  propio.
- Nada de este paso vive en el repositorio. No hay correos, IDs de cuenta ni
  ARNs, porque el repo es público.
