# ---------------------------------------------------------------------
# Glue — tratamento silver -> gold
#   Le os Parquet do silver e monta as tabelas de consumo (analiticas) no gold:
#     s3://gold/fato_contexto_mensal/ano=AAAA/   (demanda/vulnerabilidade - CadUnico)
#     s3://gold/kpi_sazonalidade/                (curva sazonal do municipio-foco)
#     s3://gold/fato_territorio/ano=AAAA/        (concentracao por distrito - Bolsa Familia SP)
#   A OFERTA (cestas distribuidas x meta 100/mes) vem do MySQL, lida direto pela dash.
# Script: glue/transformacao/transformacao_gold.py
# ---------------------------------------------------------------------

locals {
  gold_job_name      = "familia-connect-silver-para-gold"
  gold_crawler_name  = "familia-connect-gold-crawler"
  gold_database_name = "familia_connect_gold"
}

data "aws_iam_role" "glue_gold" {
  name = var.lambda_role_name
}

# Script PySpark publicado no proprio bucket gold
resource "aws_s3_object" "script_gold" {
  bucket = module.storage.bucket_ids["gold"]
  key    = "glue-scripts/transformacao_gold.py"
  source = "${path.module}/glue/transformacao/transformacao_gold.py"
  etag   = filemd5("${path.module}/glue/transformacao/transformacao_gold.py")
}

resource "aws_glue_job" "silver_para_gold" {
  name        = local.gold_job_name
  description = "Monta as tabelas analiticas de consumo da dash: silver -> gold (Parquet)"
  role_arn    = data.aws_iam_role.glue_gold.arn

  glue_version      = "4.0"
  worker_type       = "G.1X"
  number_of_workers = 2
  timeout           = 60
  max_retries       = 0

  command {
    name            = "glueetl"
    python_version  = "3"
    script_location = "s3://${module.storage.bucket_ids["gold"]}/${aws_s3_object.script_gold.key}"
  }

  default_arguments = {
    "--job-language"                     = "python"
    "--SILVER_BUCKET"                    = module.storage.bucket_ids["silver"]
    "--GOLD_BUCKET"                      = module.storage.bucket_ids["gold"]
    "--MUNICIPIO_FOCO"                   = var.gold_municipio_foco
    "--META_CESTAS"                      = tostring(var.gold_meta_cestas)
    "--CRAWLER_NAME"                     = local.gold_crawler_name
    "--TempDir"                          = "s3://${module.storage.bucket_ids["gold"]}/glue-temp/"
    "--enable-metrics"                   = "true"
    "--enable-continuous-cloudwatch-log" = "true"
  }

  tags = {
    Name  = local.gold_job_name
    Layer = "gold"
  }
}

# Dispara o job gold logo apos o job silver terminar com sucesso (encadeia silver -> gold)
resource "aws_glue_trigger" "gold_apos_silver" {
  name              = "${local.gold_job_name}-apos-silver"
  type              = "CONDITIONAL"
  enabled           = true
  start_on_creation = true

  predicate {
    conditions {
      job_name = module.glue.job_name
      state    = "SUCCEEDED"
    }
  }

  actions {
    job_name = aws_glue_job.silver_para_gold.name
  }
}

# ---------------------------------------------------------------------
# Data Catalog + Crawler (gold) — cataloga os Parquets do gold para o Athena
# ---------------------------------------------------------------------
resource "aws_glue_catalog_database" "gold" {
  name        = local.gold_database_name
  description = "Tabelas analiticas da camada gold do Familia Connect (consumo da dash)"
}

resource "aws_glue_crawler" "gold" {
  name          = local.gold_crawler_name
  description   = "Cataloga os Parquets do gold (contexto, sazonalidade e territorio)"
  database_name = aws_glue_catalog_database.gold.name
  role          = data.aws_iam_role.glue_gold.arn

  s3_target {
    path = "s3://${module.storage.bucket_ids["gold"]}/fato_contexto_mensal/"
  }
  s3_target {
    path = "s3://${module.storage.bucket_ids["gold"]}/kpi_sazonalidade/"
  }
  s3_target {
    path = "s3://${module.storage.bucket_ids["gold"]}/fato_territorio/"
  }

  schema_change_policy {
    update_behavior = "UPDATE_IN_DATABASE"
    delete_behavior = "LOG"
  }

  recrawl_policy {
    recrawl_behavior = "CRAWL_EVERYTHING"
  }

  tags = {
    Name  = local.gold_crawler_name
    Layer = "gold"
  }
}

output "glue_gold_job_name" {
  value = aws_glue_job.silver_para_gold.name
}

output "glue_gold_job_run_cmd" {
  description = "Comando para rodar o job gold manualmente (apos o silver)"
  value       = "aws glue start-job-run --job-name ${aws_glue_job.silver_para_gold.name} --region ${var.aws_region}"
}

output "glue_gold_database_name" {
  description = "Banco do Data Catalog do gold (consultar no Athena)"
  value       = aws_glue_catalog_database.gold.name
}

output "glue_gold_crawler_run_cmd" {
  description = "Comando para rodar o crawler do gold manualmente (apos o job)"
  value       = "aws glue start-crawler --name ${aws_glue_crawler.gold.name} --region ${var.aws_region}"
}
