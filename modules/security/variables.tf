variable "vpc_id" {
  type = string
}

variable "grafana_ingress_cidrs" {
  type        = list(string)
  default     = ["0.0.0.0/0"]
  description = "CIDRs liberados a acessar a dashboard Grafana (porta 3000). Restrinja ao seu IP se possível."
}