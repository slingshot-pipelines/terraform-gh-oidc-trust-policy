variable "github_repositories" {
  description = <<-EOT
    GitHub repositories allowed to assume the role, grouped by owner. Each entry has an `owner` (`type` is `organization` or `user`, `name` is its login) and a list of `repository_names`. A repository name may be `*` to trust every repository of that owner.

    The numeric owner and repository IDs are looked up with the GitHub provider, and the trust policy matches GitHub's immutable `sub` claim (`repo:<owner>@<owner_id>/<repo>@<repo_id>:*`), so a recycled owner or repository name cannot assume the role.
  EOT
  type = list(object({
    owner = object({
      type = string
      name = string
    })
    repository_names = list(string)
  }))

  validation {
    condition     = length(var.github_repositories) > 0
    error_message = "github_repositories must contain at least one element."
  }

  validation {
    condition     = alltrue([for r in var.github_repositories : length(r.repository_names) > 0])
    error_message = "Every github_repositories entry must have at least one repository_names element (use \"*\" for all repositories of the owner)."
  }

  validation {
    condition     = alltrue([for r in var.github_repositories : contains(["organization", "user"], r.owner.type)])
    error_message = "github_repositories[*].owner.type must be \"organization\" or \"user\"."
  }

  validation {
    condition = alltrue(flatten([
      for r in var.github_repositories : concat(
        [length(trimspace(r.owner.name)) > 0 && !strcontains(r.owner.name, "*")],
        [for n in r.repository_names : length(trimspace(n)) > 0 && (n == "*" || !strcontains(n, "*"))],
      )
    ]))
    error_message = "Owner names and repository names must be non-empty. The only wildcard allowed is a repository name of exactly \"*\"."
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
