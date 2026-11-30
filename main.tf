locals {
  oidc_provider_host = "token.actions.githubusercontent.com"

  organizations = toset([for r in var.github_repositories : r.owner.name if r.owner.type == "organization"])
  users         = toset([for r in var.github_repositories : r.owner.name if r.owner.type == "user"])

  repository_pairs = flatten([
    for r in var.github_repositories : [
      for n in r.repository_names : { owner = r.owner, name = n }
    ]
  ])

  explicit_repositories = toset([for p in local.repository_pairs : "${p.owner.name}/${p.name}" if p.name != "*"])
}

data "github_organization" "this" {
  for_each = local.organizations

  name = each.key
}

data "github_user" "this" {
  for_each = local.users

  username = each.key
}

data "github_repository" "this" {
  for_each = local.explicit_repositories

  full_name = each.key
}

locals {
  # Canonical login (GitHub's casing, which is what ends up in the token) and numeric ID per owner
  owners = merge(
    { for k, o in data.github_organization.this : "organization/${k}" => { login = o.login, id = o.id } },
    { for k, u in data.github_user.this : "user/${k}" => { login = u.login, id = u.id } },
  )

  subjects = distinct([
    for p in local.repository_pairs : (
      p.name == "*"
      ? "repo:${local.owners["${p.owner.type}/${p.owner.name}"].login}@${local.owners["${p.owner.type}/${p.owner.name}"].id}/*"
      : "repo:${local.owners["${p.owner.type}/${p.owner.name}"].login}@${local.owners["${p.owner.type}/${p.owner.name}"].id}/${data.github_repository.this["${p.owner.name}/${p.name}"].name}@${data.github_repository.this["${p.owner.name}/${p.name}"].repo_id}:*"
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
