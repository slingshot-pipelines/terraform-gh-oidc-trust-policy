# terraform-gh-oidc-trust-policy

Terraform module that builds the **assume-role (trust) policy** of an IAM role that GitHub Actions workflows assume through GitHub OIDC. It creates no resources: the only AWS object is an `aws_iam_policy_document` data source allowing `sts:AssumeRoleWithWebIdentity`. Pass its `json` output to an `aws_iam_role`'s `assume_role_policy` (see [terraform-gh-worker-role](https://github.com/slingshot-pipelines/terraform-gh-worker-role)).

Used by [slingshot-pipelines](https://slingshot-pipelines.github.io/docs/) components.

## Immutable subject claims

GitHub is moving the OIDC `sub` claim from mutable names (`repo:octo-org/octo-repo:ref:refs/heads/main`) to names bound to immutable IDs (`repo:octo-org@123456/octo-repo@456789:ref:refs/heads/main`); see the [changelog](https://github.blog/changelog/2026-04-23-immutable-subject-claims-for-github-actions-oidc-tokens/). A name-only trust policy can be satisfied by whoever later registers a recycled organization or repository name.

This module therefore trusts **only** the immutable format. It looks up the numeric owner and repository IDs with the GitHub provider and matches:

- `repo:<owner>@<owner_id>/<repo>@<repo_id>:*` for each named repository
- `repo:<owner>@<owner_id>/*` for a repository name of `*` (every repository of the owner)

Repositories created, renamed or transferred after 2026-07-15 use the immutable format by default. Older repositories must opt in (organization or repository OIDC settings) before they can assume a role built with this module. Not available on GitHub Enterprise Server.

## Usage

```hcl
provider "github" {
  # token with read access to the organization and repositories (GITHUB_TOKEN)
}

module "trust_policy" {
  source = "git::https://github.com/slingshot-pipelines/terraform-gh-oidc-trust-policy.git?ref=<tag>"

  github_repositories = [
    {
      owner            = { type = "organization", name = "octo-org" }
      repository_names = ["octo-repo", "another-repo"]
    },
    {
      owner            = { type = "user", name = "octocat" }
      repository_names = ["*"]
    },
  ]
}

resource "aws_iam_role" "worker" {
  name               = "github-actions-worker"
  assume_role_policy = module.trust_policy.json
}
```

`github_repositories` must contain at least one entry, and each entry at least one repository name. `*` is the only wildcard allowed (partial patterns such as `octo-*` are rejected).

## Requirements

- Terraform >= 1.9, AWS provider >= 5.0, GitHub provider (`integrations/github`) >= 6.0 (configured by the caller)
- The IAM OIDC identity provider for `token.actions.githubusercontent.com` in the target account. Its ARN is looked up unless `oidc_provider_arn` is set.
- The assumed role is trusted for every ref and environment of the listed repositories (`:*`). Narrow it in the role or with additional conditions if needed.

<!-- BEGIN_TF_DOCS -->
<!-- END_TF_DOCS -->
