# ---------------------------------------------------------------------
# Dashboard analítica — EC2 dedicada com Grafana (adicional ao do Swarm)
#   Lê DUAS fontes e responde "o CIFA, dependendo do período do ano,
#   consegue atender a demanda de cesta básica?":
#     - MySQL  (10.0.7.10): OFERTA  -> cestas distribuídas (tabela entrega) x meta
#     - Athena (gold):      DEMANDA -> contexto/sazonalidade/território (CadÚnico+Bolsa)
#   Acesso: IP público (EIP) na porta 3000.  Script: scripts/config_grafana.sh.tftpl
# ---------------------------------------------------------------------

# Workgroup Athena do gold (resultados gravados no próprio bucket gold)
module "athena_gold" {
  source = "./modules/athena"

  silver_bucket  = module.storage.bucket_ids["gold"] # "bucket de resultados" = gold
  database_name  = aws_glue_catalog_database.gold.name
  workgroup_name = "familia-connect-gold"
}

locals {
  grafana_user_data = templatefile("${path.module}/scripts/config_grafana.sh.tftpl", {
    db_host                = "10.0.7.10"
    db_name                = var.db_name
    db_username            = var.db_username
    db_password            = var.db_password
    aws_region             = var.aws_region
    gold_database          = aws_glue_catalog_database.gold.name
    athena_workgroup       = module.athena_gold.workgroup_name
    athena_output_location = module.athena_gold.results_location
    grafana_admin_password = var.grafana_admin_password
    meta_cestas            = var.gold_meta_cestas
    gold_bucket            = module.storage.bucket_ids["gold"]
  })
}

# Dashboard servida via S3 (user_data tem limite de 16 KB; o JSON cresce além disso)
resource "aws_s3_object" "grafana_dashboard" {
  bucket = module.storage.bucket_ids["gold"]
  key    = "grafana/familia-connect.json"
  source = "${path.module}/scripts/grafana-dashboard.json"
  etag   = filemd5("${path.module}/scripts/grafana-dashboard.json")
}

# Dashboard do CLIENTE (CIFA): "dependendo da época do ano, conseguimos atender a demanda?"
# Mesma EC2 e mesmos datasources da dash de admin; fica na pasta "Cliente" do Grafana.
resource "aws_s3_object" "grafana_dashboard_cliente" {
  bucket = module.storage.bucket_ids["gold"]
  key    = "grafana/familia-connect-cliente.json"
  source = "${path.module}/scripts/grafana-dashboard-cliente.json"
  etag   = filemd5("${path.module}/scripts/grafana-dashboard-cliente.json")
}

module "compute_grafana" {
  source     = "./modules/compute"
  depends_on = [module.compute_db, aws_glue_catalog_database.gold, aws_s3_object.grafana_dashboard, aws_s3_object.grafana_dashboard_cliente]

  instances = {
    grafana = {
      ami_id               = var.ami_id
      instance_type        = var.instance_type
      key_name             = module.keypair.key_name
      subnet_id            = module.network.public_subnet_a_id
      security_group_ids   = [module.security.grafana_sg_id]
      iam_instance_profile = var.iam_instance_profile_name
      user_data            = local.grafana_user_data
      name_tag             = "ec2-grafana-dash"
      associate_eip        = true
      metadata_hop_limit   = 2 # container Grafana alcança o IMDS p/ a role (datasource Athena)
    }
  }
}

output "grafana_dash_url" {
  description = "URL da dashboard analítica (admin / var.grafana_admin_password)"
  value       = "http://${module.compute_grafana.public_ips["grafana"]}:3000"
}

output "grafana_dash_cliente_url" {
  description = "URL direta da dashboard do cliente (mesma EC2 da dash de admin)"
  value       = "http://${module.compute_grafana.public_ips["grafana"]}:3000/d/familia-connect-cliente"
}

output "grafana_dash_public_ip" {
  value = module.compute_grafana.public_ips["grafana"]
}