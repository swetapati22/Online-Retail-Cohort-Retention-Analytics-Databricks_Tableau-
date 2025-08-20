# pip install databricks-sql-connector pyarrow pandas
from databricks import sql
import pandas as pd
from pathlib import Path

SERVER_HOSTNAME = "ABC"     # from SQL Warehouse > Connection details
HTTP_PATH       = "ABC"  # from Connection details
ACCESS_TOKEN    = "ABC"  # your PAT

CATALOG = "workspace"
SCHEMA  = "online_retail"

TABLES = [
    "bronze_transactions",
    "silver_transactions",
    "gold_customer_cohort",
    "gold_customer_months",
    "gold_cohort_activity",
    "gold_cohort_revenue",
    "gold_monthly_activity",
    "v_cohort_retention",
    "v_cohort_revenue_retention",
    "v_monthly_kpis",
    "v_overall_retention",
    "v_silver_transactions",
]

out_dir = Path("data_exports/online_retail")
out_dir.mkdir(parents=True, exist_ok=True)

with sql.connect(server_hostname=SERVER_HOSTNAME,
                 http_path=HTTP_PATH,
                 access_token=ACCESS_TOKEN) as conn:
    for t in TABLES:
        query = f"SELECT * FROM {CATALOG}.{SCHEMA}.{t}"
        print(f"Exporting {t} ...")
        with conn.cursor() as cur:
            cur.execute(query)
            pdf = cur.fetchall_arrow().to_pandas()  # fast → pandas via Arrow
            pdf.to_csv(out_dir / f"{t}.csv", index=False)

print(f"Done. Files in: {out_dir.resolve()}")
