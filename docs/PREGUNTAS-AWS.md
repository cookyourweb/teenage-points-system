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

## Paso B — Estado remoto de Terraform

**1. Where do you keep your Terraform state, and why not in git?**

> In a dedicated S3 bucket: versioned, encrypted with SSE-S3, and with public
> access blocked. Never in git. The state can hold sensitive values and
> resource IDs, and two people pushing state would overwrite each other. The
> bucket name has a random suffix and lives in an ignored `backend.hcl`, so the
> public repo doesn't reveal my account.

**2. How do you prevent two runs from corrupting the state?**

> State locking. Since Terraform 1.10 the S3 backend has native locking with
> `use_lockfile = true`: it writes a `.tflock` object next to the state, so a
> second run waits or fails. Before that you needed a DynamoDB table. Now it's
> one less piece to pay for and maintain.

**3. The state bucket is created by Terraform, but Terraform needs the bucket. How?**

> It's a bootstrap. A tiny config creates only the bucket, using local state.
> Then I add the S3 backend and run `terraform init -migrate-state`, so the
> bootstrap's own state moves into the bucket it created. After that, `plan`
> says "No changes", and nothing lives only on my laptop.

## Paso C — GitHub Actions con OIDC

**1. How does your CI authenticate to AWS?**

> With OIDC, with no stored access keys. On every run GitHub issues a signed
> token that says which repo and branch it comes from. An IAM OIDC provider
> verifies it, and the role's trust policy only accepts my repo's `develop`
> branch. STS gives back credentials that last one hour. Nothing long-lived
> exists, so there is nothing to leak or rotate.

**2. What's the most common mistake in that trust policy?**

> Using `StringLike` with `repo:owner/repo:*`. It looks scoped, but any branch,
> pull request or environment of the repo can then assume the role. I use
> `StringEquals` on the exact `sub` and the `aud` (`sts.amazonaws.com`). There is
> a `terraform test` that fails if a wildcard or `StringLike` ever comes back.

**3. If the role ARN isn't a secret, why store it as one?**

> It isn't a credential: without a token signed by GitHub, the ARN is useless.
> But it contains the account ID, and the repo and its logs are public. As a
> secret it stays out of the code and GitHub masks it in logs. The workflow
> also prints only the role name, not the full ARN.
