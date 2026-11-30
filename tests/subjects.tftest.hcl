mock_provider "aws" {
  mock_data "aws_iam_openid_connect_provider" {
    defaults = {
      arn = "arn:aws:iam::111122223333:oidc-provider/token.actions.githubusercontent.com"
    }
  }
}

mock_provider "github" {}

override_data {
  target = data.github_rest_api.owner["octo-org"]
  values = {
    body = "{\"login\":\"octo-org\",\"id\":123456,\"type\":\"Organization\"}"
  }
}

override_data {
  target = data.github_rest_api.owner["other-org"]
  values = {
    body = "{\"login\":\"Other-Org\",\"id\":777,\"type\":\"Organization\"}"
  }
}

override_data {
  target = data.github_rest_api.owner["octocat"]
  values = {
    body = "{\"login\":\"octocat\",\"id\":583231,\"type\":\"User\"}"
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
  target = data.github_repository.this["other-org/other-repo"]
  values = {
    name    = "Other-Repo"
    repo_id = 99
  }
}

override_data {
  target = data.github_repository.this["octocat/hello"]
  values = {
    name    = "Hello"
    repo_id = 42
  }
}

run "single_repository_all_refs" {
  command = plan

  variables {
    github_repositories = [{ owner = "octo-org", name = "octo-repo" }]
  }

  assert {
    condition     = jsonencode(output.subjects) == jsonencode(["repo:octo-org@123456/octo-repo@456789:*"])
    error_message = "Without environments, expect the immutable all-refs subject"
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

run "environments_restrict_subjects" {
  command = plan

  variables {
    github_repositories = [{
      owner        = "octo-org"
      name         = "octo-repo"
      environments = ["prod", "Staging env"]
    }]
  }

  assert {
    condition = jsonencode(output.subjects) == jsonencode([
      "repo:octo-org@123456/octo-repo@456789:environment:prod",
      "repo:octo-org@123456/octo-repo@456789:environment:Staging env",
    ])
    error_message = "With environments, only environment subjects are trusted"
  }
}

run "mixed_repositories_user_owner_and_dedupe" {
  command = plan

  variables {
    github_repositories = [
      { owner = "other-org", name = "other-repo", environments = ["prod"] },
      { owner = "octocat", name = "hello" },
      { owner = "octocat", name = "hello" },
    ]
  }

  assert {
    condition = jsonencode(output.subjects) == jsonencode([
      "repo:Other-Org@777/Other-Repo@99:environment:prod",
      "repo:octocat@583231/Hello@42:*",
    ])
    error_message = "Expected canonical casing, per-repository environments, user owner and deduplication"
  }
}

run "explicit_oidc_provider_arn" {
  command = plan

  variables {
    oidc_provider_arn   = "arn:aws:iam::999988887777:oidc-provider/token.actions.githubusercontent.com"
    github_repositories = [{ owner = "octo-org", name = "octo-repo" }]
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

run "rejects_wildcard_repository_name" {
  command = plan
  variables {
    github_repositories = [{ owner = "octo-org", name = "*" }]
  }
  expect_failures = [var.github_repositories]
}

run "rejects_partial_wildcard_name" {
  command = plan
  variables {
    github_repositories = [{ owner = "octo-org", name = "octo-*" }]
  }
  expect_failures = [var.github_repositories]
}

run "rejects_wildcard_owner" {
  command = plan
  variables {
    github_repositories = [{ owner = "*", name = "octo-repo" }]
  }
  expect_failures = [var.github_repositories]
}

run "rejects_empty_owner_and_slug_in_name" {
  command = plan
  variables {
    github_repositories = [{ owner = "", name = "octo-org/octo-repo" }]
  }
  expect_failures = [var.github_repositories]
}

run "rejects_wildcard_environment" {
  command = plan
  variables {
    github_repositories = [{ owner = "octo-org", name = "octo-repo", environments = ["prod-*"] }]
  }
  expect_failures = [var.github_repositories]
}

run "rejects_empty_environment" {
  command = plan
  variables {
    github_repositories = [{ owner = "octo-org", name = "octo-repo", environments = [""] }]
  }
  expect_failures = [var.github_repositories]
}
