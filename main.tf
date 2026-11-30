locals {
  oidc_provider_host = "token.actions.githubusercontent.com"

  repositories = [
    for s in distinct(var.github_repositories) : {
      owner = split("/", s)[0]
      name  = split("/", s)[1]
    }
  ]

  owners                = toset([for r in local.repositories : r.owner])
  explicit_repositories = toset([for r in local.repositories : "${r.owner}/${r.name}" if r.name != "*"])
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

  subjects = distinct([
    for r in local.repositories : (
      r.name == "*"
      ? "repo:${local.owner_accounts[r.owner].login}@${local.owner_accounts[r.owner].id}/*"
      : "repo:${local.owner_accounts[r.owner].login}@${local.owner_accounts[r.owner].id}/${data.github_repository.this["${r.owner}/${r.name}"].name}@${data.github_repository.this["${r.owner}/${r.name}"].repo_id}:*"
    )
  ])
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
