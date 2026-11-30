variable "github_repositories" {
  description = <<-EOT
    GitHub repositories allowed to assume the role. Each has an `owner` (organization or user login), a repository `name` and optional `environments`.

    When `environments` is empty, the role trusts every ref, pull request and environment of the repository. When it is set, the role trusts only jobs that run in one of those environments. Environment names are case-sensitive and cannot contain wildcards. Combine this with protection rules on the environments.

    The numeric owner and repository IDs are looked up with the GitHub provider, and the trust policy matches GitHub's immutable `sub` claim (`repo:<owner>@<owner_id>/<repo>@<repo_id>:*` or `...:environment:<environment>`), so a recycled owner or repository name cannot assume the role.
  EOT
  type = list(object({
    owner        = string
    name         = string
    environments = optional(list(string), [])
  }))

  validation {
    condition     = length(var.github_repositories) > 0
    error_message = "github_repositories must contain at least one element."
  }

  validation {
    condition = alltrue(flatten([
      for r in var.github_repositories : [
        for v in [r.owner, r.name] : can(regex("^[^/*?\\s]+$", v))
      ]
    ]))
    error_message = "github_repositories[*].owner and name must be non-empty and cannot contain \"/\", whitespace or the wildcards \"*\" and \"?\"."
  }

  validation {
    condition = alltrue(flatten([
      for r in var.github_repositories : [
        for e in r.environments : can(regex("^[^*?]+$", e)) && length(trimspace(e)) > 0
      ]
    ]))
    error_message = "github_repositories[*].environments must be non-empty names without the wildcards \"*\" and \"?\"."
  }
}

variable "oidc_provider_arn" {
  description = "ARN of the IAM OIDC identity provider for GitHub Actions (`token.actions.githubusercontent.com`). When null, it is looked up in the current AWS account"
  type        = string
  default     = null
}

variable "audience" {
  description = "Expected `aud` claim of the OIDC token. `sts.amazonaws.com` is what aws-actions/configure-aws-credentials requests by default"
  type        = string
  default     = "sts.amazonaws.com"
}
