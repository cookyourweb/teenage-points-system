# Preguntas de entrevista sobre AWS

Tres preguntas por paso, con la respuesta que daría yo. Cada respuesta se
apoya en algo que hice en este proyecto. Las decisiones están en `docs/adr/`.

## Paso A — Guardarraíles de la cuenta

**1. How do you make sure you don't get a surprise bill on AWS?**

> Before creating any resource I set an AWS Budget: 5 dollars a month, with
> email alerts at 20 % and 80 % of actual cost. But a budget only notifies, it
> doesn't stop anything. So the real hard limit is the account itself: it's on
> the free plan with credits, and I never upgrade it. Later every resource gets
> cost tags, so I can see what is spending.

**2. Your budget never fired an alert, but you were using credits. Why?**

> Because AWS Budgets includes credits by default, so the net cost stays at
> zero. On an account with credits, the alerts would never fire. I checked
> `describe-budget`, saw `IncludeCredit: true` and changed it to `false`. Now
> the budget tracks real consumption, even when credits pay for it.

**3. Do you use the root user? How do you protect the account?**

> No. I work day to day through IAM Identity Center, with a role. I checked it
> with `aws sts get-caller-identity`, which returns an assumed role, not root.
> The owner identity has MFA: a TOTP app on my phone, which works from any
> computer. It also signs in through Google, which has 2-step verification.
> The owner identity is only for account-level changes.
