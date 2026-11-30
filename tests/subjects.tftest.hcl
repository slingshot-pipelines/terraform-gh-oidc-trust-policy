mock_provider "aws" {
  mock_data "aws_iam_openid_connect_provider" {
    defaults = {
      arn = "arn:aws:iam::111122223333:oidc-provider/token.actions.githubusercontent.com"
    }
  }
}

mock_provider "github" {}

override_data {
  target = data.github_organization.this["octo-org"]
  values = {
    id    = "123456"
    login = "octo-org"
  }
}

override_data {
  target = data.github_organization.this["other-org"]
  values = {
    id    = "777"
    login = "Other-Org"
  }
}

override_data {
  target = data.github_user.this["octocat"]
  values = {
    id    = "583231"
    login = "octocat"
  }
}

override_data {
  target = data.github_repository.this["octo-org/octo-repo"]
  values = {
    name    = "octo-repo"
    repo_id = 456789
  }
}

override_data {
  target = data.github_repository.this["octocat/hello"]
  values = {
    name    = "Hello"
    repo_id = 42
  }
}

run "single_repository" {
  command = plan

  variables {
    github_repositories = [{
      owner            = { type = "organization", name = "octo-org" }
      repository_names = ["octo-repo"]
    }]
  }

  assert {
    condition     = jsonencode(output.subjects) == jsonencode(["repo:octo-org@123456/octo-repo@456789:*"])
    error_message = "Expected the immutable per-repository subject"
  }

  # The policy document's JSON is mocked, so assert on the configured statement instead
  assert {
    condition     = one(data.aws_iam_policy_document.trust.statement).effect == "Allow" && one(data.aws_iam_policy_document.trust.statement).actions == toset(["sts:AssumeRoleWithWebIdentity"])
    error_message = "Trust policy must allow only sts:AssumeRoleWithWebIdentity"
  }

  assert {
    condition = jsonencode({
      for c in one(data.aws_iam_policy_document.trust.statement).condition : "${c.test} ${c.variable}" => c.values
      }) == jsonencode({
      "StringEquals token.actions.githubusercontent.com:aud" = ["sts.amazonaws.com"]
      "StringLike token.actions.githubusercontent.com:sub"   = ["repo:octo-org@123456/octo-repo@456789:*"]
    })
    error_message = "Trust policy must constrain aud and the immutable sub"
  }

  assert {
    condition     = one(one(data.aws_iam_policy_document.trust.statement).principals).identifiers == toset(["arn:aws:iam::111122223333:oidc-provider/token.actions.githubusercontent.com"])
    error_message = "Provider ARN should come from the account lookup"
  }
}

run "wildcard_and_user_owner" {
  command = plan

  variables {
    github_repositories = [
      {
        owner            = { type = "organization", name = "other-org" }
        repository_names = ["*"]
      },
      {
        owner            = { type = "user", name = "octocat" }
        repository_names = ["hello"]
      },
    ]
  }

  override_data {
    target = data.github_repository.this["octocat/hello"]
    values = {
      name    = "Hello"
      repo_id = 42
    }
  }

  assert {
    condition     = jsonencode(output.subjects) == jsonencode(["repo:Other-Org@777/*", "repo:octocat@583231/Hello@42:*"])
    error_message = "Expected canonical casing, owner-wide wildcard and user owner"
  }
}

run "explicit_oidc_provider_arn" {
  command = plan

  variables {
    oidc_provider_arn = "arn:aws:iam::999988887777:oidc-provider/token.actions.githubusercontent.com"
    github_repositories = [{
      owner            = { type = "organization", name = "octo-org" }
      repository_names = ["octo-repo"]
    }]
  }

  assert {
    condition     = one(one(data.aws_iam_policy_document.trust.statement).principals).identifiers == toset(["arn:aws:iam::999988887777:oidc-provider/token.actions.githubusercontent.com"])
    error_message = "Explicit provider ARN should be used"
  }
}

run "rejects_empty_list" {
  command = plan
  variables {
    github_repositories = []
  }
  expect_failures = [var.github_repositories]
}

run "rejects_empty_repository_names" {
  command = plan
  variables {
    github_repositories = [{
      owner            = { type = "organization", name = "octo-org" }
      repository_names = []
    }]
  }
  expect_failures = [var.github_repositories]
}

run "rejects_bad_owner_type" {
  command = plan
  variables {
    github_repositories = [{
      owner            = { type = "team", name = "octo-org" }
      repository_names = ["octo-repo"]
    }]
  }
  expect_failures = [var.github_repositories]
}

run "rejects_partial_wildcard" {
  command = plan
  variables {
    github_repositories = [{
      owner            = { type = "organization", name = "octo-org" }
      repository_names = ["octo-*"]
    }]
  }
  expect_failures = [var.github_repositories]
}
