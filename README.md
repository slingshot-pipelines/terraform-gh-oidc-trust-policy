# terraform-gh-oidc-trust-policy

Terraform module that builds the **assume-role (trust) policy** of an IAM role that GitHub Actions workflows assume through GitHub OIDC. It creates no resources: the only AWS object is an `aws_iam_policy_document` data source allowing `sts:AssumeRoleWithWebIdentity`. Pass its `json` output to an `aws_iam_role`'s `assume_role_policy` (see [terraform-gh-worker-role](https://github.com/slingshot-pipelines/terraform-gh-worker-role)).

Used by [slingshot-pipelines](https://slingshot-pipelines.github.io/docs/) components.

## Immutable subject claims

GitHub is moving the OIDC `sub` claim from mutable names (`repo:octo-org/octo-repo:ref:refs/heads/main`) to names bound to immutable IDs (`repo:octo-org@123456/octo-repo@456789:ref:refs/heads/main`); see the [changelog](https://github.blog/changelog/2026-04-23-immutable-subject-claims-for-github-actions-oidc-tokens/). A name-only trust policy can be satisfied by whoever later registers a recycled organization or repository name.

This module therefore trusts **only** the immutable format. It looks up the numeric owner ID (`github_rest_api` on `users/<owner>`, which works for users and organizations alike) and repository ID (`github_repository`) with the GitHub provider and matches:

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
    "octo-org/octo-repo",
    "octo-org/another-repo",
    "octocat/*",
  ]
}

resource "aws_iam_role" "worker" {
  name               = "github-actions-worker"
  assume_role_policy = module.trust_policy.json
}
```

`github_repositories` is a list of `<owner>/<repo>` slugs, with at least one element. The owner may be an organization or a user. A repo of `*` (`octo-org/*`) trusts every repository of the owner; it is the only wildcard allowed (partial patterns such as `octo-org/octo-*` are rejected).

## Requirements

- Terraform >= 1.9, AWS provider >= 5.0, GitHub provider (`integrations/github`) >= 6.0 (configured by the caller)
- The IAM OIDC identity provider for `token.actions.githubusercontent.com` in the target account. Its ARN is looked up unless `oidc_provider_arn` is set.
- The assumed role is trusted for every ref and environment of the listed repositories (`:*`). Narrow it in the role or with additional conditions if needed.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
|------|---------|
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.9 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | >= 5.0 |
| <a name="requirement_github"></a> [github](#requirement\_github) | >= 6.0 |

## Providers

| Name | Version |
|------|---------|
| <a name="provider_aws"></a> [aws](#provider\_aws) | >= 5.0 |
| <a name="provider_github"></a> [github](#provider\_github) | >= 6.0 |

## Modules

No modules.

## Resources

| Name | Type |
|------|------|
| [aws_iam_openid_connect_provider.github](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_openid_connect_provider) | data source |
| [aws_iam_policy_document.trust](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document) | data source |
| [github_organization.this](https://registry.terraform.io/providers/integrations/github/latest/docs/data-sources/organization) | data source |
| [github_repository.this](https://registry.terraform.io/providers/integrations/github/latest/docs/data-sources/repository) | data source |
| [github_user.this](https://registry.terraform.io/providers/integrations/github/latest/docs/data-sources/user) | data source |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_audience"></a> [audience](#input\_audience) | Expected `aud` claim of the OIDC token. `sts.amazonaws.com` is what aws-actions/configure-aws-credentials requests by default | `string` | `"sts.amazonaws.com"` | no |
| <a name="input_github_repositories"></a> [github\_repositories](#input\_github\_repositories) | GitHub repositories allowed to assume the role, grouped by owner. Each entry has an `owner` (`type` is `organization` or `user`, `name` is its login) and a list of `repository_names`. A repository name may be `*` to trust every repository of that owner.<br/><br/>The numeric owner and repository IDs are looked up with the GitHub provider, and the trust policy matches GitHub's immutable `sub` claim (`repo:<owner>@<owner_id>/<repo>@<repo_id>:*`), so a recycled owner or repository name cannot assume the role. | <pre>list(object({<br/>    owner = object({<br/>      type = string<br/>      name = string<br/>    })<br/>    repository_names = list(string)<br/>  }))</pre> | n/a | yes |
| <a name="input_oidc_provider_arn"></a> [oidc\_provider\_arn](#input\_oidc\_provider\_arn) | ARN of the IAM OIDC identity provider for GitHub Actions (`token.actions.githubusercontent.com`). When null, it is looked up in the current AWS account | `string` | `null` | no |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_json"></a> [json](#output\_json) | Assume-role (trust) policy document JSON, for the `assume_role_policy` of an `aws_iam_role` |
| <a name="output_subjects"></a> [subjects](#output\_subjects) | The immutable OIDC `sub` patterns the policy trusts |
<!-- END_TF_DOCS -->
