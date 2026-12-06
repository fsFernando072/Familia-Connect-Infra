"""
AWS Glue (PySpark) - silver -> gold

Le os Parquet tratados do bucket silver e monta as tabelas de consumo (analiticas)
no bucket gold, prontas para o Athena catalogar e a dashboard consultar.

A dashboard responde: "o CIFA, dependendo do periodo do ano, consegue atender a
demanda de cesta basica?". A OFERTA (cestas distribuidas x meta de 100/mes) vem do
MySQL da aplicacao, lido direto pela dash. O GOLD cobre o CONTEXTO EXTERNO:
a DEMANDA/vulnerabilidade e sua SAZONALIDADE, e o recorte TERRITORIAL.

Entradas (silver):
  s3://<SILVER>/cadunico/ano=AAAA/...            (Base 1 - CadUnico, mensal, por municipio/IBGE)
  s3://<SILVER>/bolsa-familia-sp/ano=AAAA/...    (Base 2 - Bolsa Familia SP, anual, por distrito)

Saidas (gold):
  s3://<GOLD>/fato_contexto_mensal/ano=AAAA/     (grao: municipio x ano x mes) - demanda/vulnerabilidade
  s3://<GOLD>/kpi_sazonalidade/                  (grao: mes 1..12) - curva sazonal do municipio-foco
  s3://<GOLD>/fato_territorio/ano=AAAA/          (grao: distrito x ano) - concentracao geografica

Parametros (definidos em glue-gold.tf):
  --SILVER_BUCKET    (obrigatorio)
  --GOLD_BUCKET      (obrigatorio)
  --MUNICIPIO_FOCO   (opcional, padrao 3550308 = Sao Paulo/SP) codigo IBGE para a sazonalidade
  --META_CESTAS      (opcional, padrao 100) meta mensal de cestas do CIFA (linha de referencia)
  --CRAWLER_NAME     (opcional) crawler do gold, iniciado ao final
"""

import sys

import boto3
from awsglue.context import GlueContext
from awsglue.job import Job
from awsglue.utils import getResolvedOptions
from pyspark.context import SparkContext
from pyspark.sql import Window
from pyspark.sql import functions as F

# getResolvedOptions exige declarar os argumentos; os opcionais so entram se vierem em sys.argv
OPCIONAIS = [n for n in ("MUNICIPIO_FOCO", "META_CESTAS", "CRAWLER_NAME") if f"--{n}" in sys.argv]
args = getResolvedOptions(sys.argv, ["JOB_NAME", "SILVER_BUCKET", "GOLD_BUCKET"] + OPCIONAIS)

SILVER = args["SILVER_BUCKET"]
GOLD = args["GOLD_BUCKET"]
MUNICIPIO_FOCO = str(args.get("MUNICIPIO_FOCO", "3550308"))  # Sao Paulo/SP
META_CESTAS = int(args.get("META_CESTAS", "100"))
CRAWLER_NAME = args.get("CRAWLER_NAME")

sc = SparkContext()
glue = GlueContext(sc)
spark = glue.spark_session
spark.conf.set("spark.sql.sources.partitionOverwriteMode", "dynamic")
job = Job(glue)
job.init(args["JOB_NAME"], args)

s3 = boto3.client("s3")


# ---------------------------------------------------------------------------
# Utilitarios
# ---------------------------------------------------------------------------
def tem_parquet(prefixo):
    """True se existir ao menos um .parquet sob s3://SILVER/prefixo (evita ler 'pasta' vazia)."""
    for page in s3.get_paginator("list_objects_v2").paginate(Bucket=SILVER, Prefix=prefixo):
        if any(o["Key"].lower().endswith(".parquet") for o in page.get("Contents", [])):
            return True
    return False


def gravar(df, destino, particao="ano"):
    """Grava Parquet no gold, particionado (overwrite dinamico por particao)."""
    if particao:
        escrita = df.repartition(particao).write.mode("overwrite").partitionBy(particao)
    else:
        escrita = df.coalesce(1).write.mode("overwrite")
    escrita.parquet(f"s3://{GOLD}/{destino}/")


def limpar_marcadores_folder():
    """Remove os objetos vazios '*_$folder$' que o conector S3 do Hadoop cria ao gravar."""
    chaves = []
    for pagina in s3.get_paginator("list_objects_v2").paginate(Bucket=GOLD):
        chaves += [o["Key"] for o in pagina.get("Contents", []) if o["Key"].endswith("_$folder$")]
    for i in range(0, len(chaves), 1000):
        s3.delete_objects(
            Bucket=GOLD,
            Delete={"Objects": [{"Key": k} for k in chaves[i:i + 1000]], "Quiet": True},
        )
    print(f"[limpeza] {len(chaves)} marcadores _$folder$ removidos de s3://{GOLD}/")


# ---------------------------------------------------------------------------
# fato_contexto_mensal  (CadUnico)  -> DEMANDA / vulnerabilidade, grao municipio x ano x mes
# ---------------------------------------------------------------------------
def construir_contexto_mensal():
    cad = spark.read.parquet(f"s3://{SILVER}/cadunico/")

    # colunas de contagem que podem faltar em algum ano entram como 0
    contagens = [
        "qtd_familias_atualizadas",
        "qtd_familias_pobreza_pbf",
        "qtd_familias_baixa_renda",
        "qtd_familias_rfpc_ate_meio_sm",
        "qtd_familias_renda_zero",
    ]
    for c in contagens:
        if c not in cad.columns:
            cad = cad.withColumn(c, F.lit(0))
    if "taxa_atualizacao_cadastral" not in cad.columns:
        cad = cad.withColumn("taxa_atualizacao_cadastral", F.lit(None).cast("double"))

    fato = cad.select(
        F.col("codigo_ibge").cast("string").alias("codigo_ibge"),
        F.col("ano").cast("int").alias("ano"),
        F.col("mes").cast("int").alias("mes"),
        F.col("ano_mes"),
        *[F.coalesce(F.col(c), F.lit(0)).cast("long").alias(c) for c in contagens],
        F.col("taxa_atualizacao_cadastral").cast("double").alias("taxa_atualizacao_cadastral"),
    )

    # PUBLICO-ALVO da cesta basica = familias em pobreza (PBF) + familias de renda zero
    fato = fato.withColumn(
        "publico_alvo_cesta",
        (F.col("qtd_familias_pobreza_pbf") + F.col("qtd_familias_renda_zero")).cast("long"),
    ).withColumn(
        "municipio_foco",
        (F.col("codigo_ibge") == F.lit(MUNICIPIO_FOCO)),
    )

    total = fato.count()
    gravar(fato, "fato_contexto_mensal", particao="ano")
    print(f"[contexto] {total} linhas em s3://{GOLD}/fato_contexto_mensal/ (foco={MUNICIPIO_FOCO})")
    return fato


# ---------------------------------------------------------------------------
# kpi_sazonalidade  -> curva do ano (grao mes 1..12) para o municipio-foco
#   responde "dependendo do periodo do ano": indice_sazonal por mes
# ---------------------------------------------------------------------------
def construir_sazonalidade(contexto):
    base = contexto.filter(F.col("codigo_ibge") == F.lit(MUNICIPIO_FOCO))
    escopo = f"municipio {MUNICIPIO_FOCO}"
    if base.count() == 0:
        # fallback: municipio-foco ausente no silver -> usa o agregado de todos os municipios
        print(f"[sazonalidade] AVISO: sem dados para {MUNICIPIO_FOCO}; usando agregado nacional")
        base = contexto
        escopo = "agregado (todos os municipios)"

    # demanda media de cada mes-calendario (media entre os anos disponiveis)
    por_mes = (
        base.groupBy("mes")
        .agg(F.avg("publico_alvo_cesta").alias("demanda_media_mes"))
    )

    media_geral = por_mes.agg(F.avg("demanda_media_mes").alias("m")).first()["m"] or 0.0

    saz = (
        por_mes.withColumn("demanda_media_geral", F.lit(media_geral))
        .withColumn(
            "indice_sazonal",
            F.when(F.lit(media_geral) == 0, F.lit(None).cast("double"))
            .otherwise(F.round(F.col("demanda_media_mes") / F.lit(media_geral), 4)),
        )
        .withColumn(
            "classificacao",
            F.when(F.col("indice_sazonal") >= 1.05, F.lit("pico"))
            .when(F.col("indice_sazonal") <= 0.95, F.lit("vale"))
            .otherwise(F.lit("normal")),
        )
        .withColumn("demanda_media_mes", F.round("demanda_media_mes", 1))
        .withColumn("meta_cestas_mes", F.lit(META_CESTAS))   # linha de referencia da meta do CIFA
        .withColumn("escopo", F.lit(escopo))
        .orderBy("mes")
    )

    total = saz.count()
    gravar(saz, "kpi_sazonalidade", particao=None)
    print(f"[sazonalidade] {total} meses em s3://{GOLD}/kpi_sazonalidade/ (escopo={escopo})")


# ---------------------------------------------------------------------------
# fato_territorio  (Bolsa Familia SP)  -> concentracao por distrito, grao distrito x ano
# ---------------------------------------------------------------------------
def construir_territorio():
    bf = spark.read.parquet(f"s3://{SILVER}/bolsa-familia-sp/")

    base = bf.select(
        F.col("distrito").cast("string").alias("distrito"),
        F.col("distrito_original").cast("string").alias("distrito_original"),
        F.col("ano").cast("int").alias("ano"),
        F.coalesce(F.col("total_familias"), F.lit(0)).cast("long").alias("familias_bolsa_familia"),
    )

    w_ano = Window.partitionBy("ano")
    w_rank = Window.partitionBy("ano").orderBy(F.col("familias_bolsa_familia").desc())

    fato = (
        base.withColumn("total_ano", F.sum("familias_bolsa_familia").over(w_ano))
        .withColumn(
            "participacao_ano",
            F.when(F.col("total_ano") == 0, F.lit(None).cast("double"))
            .otherwise(F.round(F.col("familias_bolsa_familia") / F.col("total_ano"), 4)),
        )
        .withColumn("ranking_ano", F.row_number().over(w_rank))
        .drop("total_ano")
    )

    total = fato.count()
    gravar(fato, "fato_territorio", particao="ano")
    print(f"[territorio] {total} linhas em s3://{GOLD}/fato_territorio/")


# ---------------------------------------------------------------------------
# Orquestracao
# ---------------------------------------------------------------------------
resumo = {}

if tem_parquet("cadunico/"):
    contexto = construir_contexto_mensal()
    construir_sazonalidade(contexto)
    resumo["contexto_mensal"] = "ok"
    resumo["sazonalidade"] = "ok"
else:
    print("[contexto] AVISO: nenhum Parquet em silver/cadunico/ - tabelas de demanda puladas")
    resumo["contexto_mensal"] = "pulado (sem dados no silver)"
    resumo["sazonalidade"] = "pulado (sem dados no silver)"

if tem_parquet("bolsa-familia-sp/"):
    construir_territorio()
    resumo["territorio"] = "ok"
else:
    print("[territorio] AVISO: nenhum Parquet em silver/bolsa-familia-sp/ - tabela de territorio pulada")
    resumo["territorio"] = "pulado (sem dados no silver)"

limpar_marcadores_folder()
print(f"[resumo] {resumo}")

if all(v.startswith("pulado") for v in resumo.values()):
    raise RuntimeError("Nenhuma base tinha Parquet no silver: nada foi gravado no gold.")


def iniciar_crawler():
    """Cataloga o gold no Data Catalog. Nao derruba o job se falhar."""
    if not CRAWLER_NAME:
        return
    cliente = boto3.client("glue")
    try:
        cliente.start_crawler(Name=CRAWLER_NAME)
        print(f"[crawler] {CRAWLER_NAME} iniciado")
    except cliente.exceptions.CrawlerRunningException:
        print(f"[crawler] {CRAWLER_NAME} ja esta em execucao")
    except Exception as e:  # noqa: BLE001
        print(f"[crawler] AVISO: nao foi possivel iniciar {CRAWLER_NAME}: {e}")


iniciar_crawler()

job.commit()
