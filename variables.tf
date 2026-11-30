variable "github_repositories" {
  description = <<-EOT
    GitHub repositories allowed to assume the role, as `<owner>/<repo>` slugs. The repository may be `*` to trust every repository of the owner (`<owner>/*`). The owner can be an organization or a user.

    The numeric owner and repository IDs are looked up with the GitHub provider, and the trust policy matches GitHub's immutable `sub` claim (`repo:<owner>@<owner_id>/<repo>@<repo_id>:*`), so a recycled owner or repository name cannot assume the role.
  EOT
  type        = list(string)

  validation {
    condition     = length(var.github_repositories) > 0
    error_message = "github_repositories must contain at least one element."
  }

  validation {
    condition     = alltrue([for s in var.github_repositories : can(regex("^[^/*\\s]+/([^/*\\s]+|\\*)$", s))])
    error_message = "Every github_repositories element must be an \"<owner>/<repo>\" slug. The only wildcard allowed is a repo of exactly \"*\"."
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
