output "json" {
  description = "Assume-role (trust) policy document JSON, for the `assume_role_policy` of an `aws_iam_role`"
  value       = data.aws_iam_policy_document.trust.json
}

output "subjects" {
  description = "The immutable OIDC `sub` patterns the policy trusts"
  value       = local.subjects
}
