output "namespace" {
  description = "Application namespace."
  value       = kubernetes_namespace.this.metadata[0].name
}

output "service_account_name" {
  description = "Application service account name."
  value       = kubernetes_service_account.this.metadata[0].name
}

output "ingress_hostname" {
  description = "ALB hostname assigned to the Ingress (populated after provisioning)."
  value       = try(kubernetes_ingress_v1.this[0].status[0].load_balancer[0].ingress[0].hostname, null)
}

output "waf_web_acl_arn" {
  description = "WAFv2 web ACL ARN (null when WAF disabled)."
  value       = try(aws_wafv2_web_acl.this[0].arn, null)
}
