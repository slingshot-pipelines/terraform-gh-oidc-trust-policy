locals {
  oidc_provider_host = "token.actions.githubusercontent.com"

  owners                = toset([for r in var.github_repositories : r.owner])
  explicit_repositories = toset([for r in var.github_repositories : "${r.owner}/${r.name}"])
}

# Works for both users and organizations; the body includes `type`, `id` and `login`
data "github_rest_api" "owner" {
  for_each = local.owners

  endpoint = "users/${each.key}"
}

data "github_repository" "this" {
  for_each = local.explicit_repositories

  full_name = each.key
}

locals {
  # Canonical login (GitHub's casing, which is what ends up in the token) and numeric ID per owner
  owner_accounts = { for k, d in data.github_rest_api.owner : k => jsondecode(d.body) }

  repository_bases = {
    for k in local.explicit_repositories : k => "repo:${local.owner_accounts[split("/", k)[0]].login}@${local.owner_accounts[split("/", k)[0]].id}/${data.github_repository.this[k].name}@${data.github_repository.this[k].repo_id}"
  }

  # No environments: every ref, pull request and environment. Otherwise only the listed environments
  subjects = distinct(flatten([
    for r in var.github_repositories : (
      length(r.environments) == 0
      ? ["${local.repository_bases["${r.owner}/${r.name}"]}:*"]
      : [for e in r.environments : "${local.repository_bases["${r.owner}/${r.name}"]}:environment:${e}"]
    )
  ]))
}

data "aws_iam_openid_connect_provider" "github" {
  count = var.oidc_provider_arn == null ? 1 : 0

  url = "https://${local.oidc_provider_host}"
}

data "aws_iam_policy_document" "trust" {
  statement {
    sid     = "GitHubActionsOidc"
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [var.oidc_provider_arn != null ? var.oidc_provider_arn : data.aws_iam_openid_connect_provider.github[0].arn]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.oidc_provider_host}:aud"
      values   = [var.audience]
    }

    condition {
      test     = "StringLike"
      variable = "${local.oidc_provider_host}:sub"
      values   = local.subjects
    }
  }
}
