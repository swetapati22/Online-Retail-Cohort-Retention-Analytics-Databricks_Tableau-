-- Databricks notebook source
-- MAGIC %md
-- MAGIC # 2_silver_standardize.sql
-- MAGIC - Purpose: Convert Bronze (raw strings) into a clean, typed, analysis-ready table that encodes our business rules for valid customer activity. Silver is the single source of truth for downstream cohort/retention modeling.

-- COMMAND ----------

-- MAGIC %md
-- MAGIC #### Inputs
-- MAGIC   - workspace.online_retail.bronze_transactions (raw CSV landed as Delta)
-- MAGIC   - All columns are strings: InvoiceNo, StockCode, Description, Quantity, InvoiceDate, UnitPrice, CustomerID, Country
-- MAGIC
-- MAGIC #### Silver business rules (why rows may be dropped):
-- MAGIC   1. Customer attribution → keep only rows with a known CustomerID.
-- MAGIC     -  Rationale: No ID → can’t assign a cohort or measure retention.
-- MAGIC
-- MAGIC   2. Genuine positive activity → Quantity > 0.
-- MAGIC     - Rationale: Negative or zero quantities are returns/fixes; don’t represent active use.
-- MAGIC
-- MAGIC   3. Valid timestamp → InvoiceDate must parse to a TIMESTAMP.
-- MAGIC     - Rationale: Cohorts and retention are time-based; unplaced rows break timelines.
-- MAGIC
-- MAGIC   4. Exclude cancellations → InvoiceNo NOT LIKE 'C%'.
-- MAGIC     - Rationale: “C”-prefixed invoices are reversals; not customer activity.
-- MAGIC
-- MAGIC #### Silver enrichments:
-- MAGIC   - LineAmount = Quantity * UnitPrice (typed)
-- MAGIC   - ActivityMonth = DATE_TRUNC('month', InvoiceDate)
-- MAGIC
-- MAGIC #### Design goals
-- MAGIC   - Idempotent (drop & recreate)
-- MAGIC   - Typed (INT, DECIMAL, TIMESTAMP)
-- MAGIC   - Auditable (diagnostics show how many rows each rule removes)
-- MAGIC   - Fast (Delta table; optional OPTIMIZE)

-- COMMAND ----------

-- MAGIC %md
-- MAGIC Session & schema

-- COMMAND ----------

USE CATALOG workspace;
USE SCHEMA online_retail;

-- COMMAND ----------

SELECT COUNT(*) FROM bronze_transactions;
SELECT * FROM bronze_transactions LIMIT 10;

-- COMMAND ----------

-- MAGIC %md
-- MAGIC #### Diagnostics – how many rows pass each rule?

-- COMMAND ----------

-- Rule-by-rule and all-rules counts (fast)
SELECT
  (SELECT COUNT(*) FROM bronze_transactions) AS bronze_total,

  (SELECT COUNT(*) FROM bronze_transactions
    WHERE NULLIF(TRIM(CustomerID),'') IS NOT NULL) AS with_customer,

  (SELECT COUNT(*) FROM bronze_transactions
    WHERE TRY_CAST(NULLIF(TRIM(Quantity), '') AS INT) > 0) AS qty_gt0,

  (SELECT COUNT(*) FROM bronze_transactions
    WHERE InvoiceNo LIKE 'C%') AS cancellations_rows,

  (SELECT COUNT(*) FROM bronze_transactions
    WHERE COALESCE(
      TRY_TO_TIMESTAMP(InvoiceDate,'d/M/yyyy H:mm'),
      TRY_TO_TIMESTAMP(InvoiceDate,'M/d/yyyy H:mm'),
      TRY_TO_TIMESTAMP(InvoiceDate,'yyyy-MM-dd HH:mm:ss'),
      TRY_TO_TIMESTAMP(InvoiceDate)
    ) IS NOT NULL) AS parsable_date,

  (SELECT COUNT(*) FROM bronze_transactions
    WHERE NULLIF(TRIM(CustomerID),'') IS NOT NULL
      AND TRY_CAST(NULLIF(TRIM(Quantity),'') AS INT) > 0
      AND InvoiceNo NOT LIKE 'C%'
      AND COALESCE(
        TRY_TO_TIMESTAMP(InvoiceDate,'d/M/yyyy H:mm'),
        TRY_TO_TIMESTAMP(InvoiceDate,'M/d/yyyy H:mm'),
        TRY_TO_TIMESTAMP(InvoiceDate,'yyyy-MM-dd HH:mm:ss'),
        TRY_TO_TIMESTAMP(InvoiceDate)
      ) IS NOT NULL) AS survive_all_rules;

-- COMMAND ----------

-- MAGIC %md
-- MAGIC #### Analysis:
-- MAGIC #### Silver Layer Diagnostics – Rule Survival Counts
-- MAGIC
-- MAGIC We ran rule-by-rule counts to understand how many rows survive each **business logic filter** before landing in the Silver table.
-- MAGIC
-- MAGIC | Metric              | Count   | Explanation |
-- MAGIC |---------------------|---------|-------------|
-- MAGIC | **bronze_total**    | 541,909 | Raw row count from Bronze (all ingested CSV rows). |
-- MAGIC | **with_customer**   | 406,829 | Rows that have a non-null `CustomerID`. ~135k rows dropped because they cannot be attributed to a customer. |
-- MAGIC | **qty_gt0**         | 531,285 | Rows where `Quantity > 0`. ~10k rows dropped because they represent returns, cancellations, or data errors (negative/zero). |
-- MAGIC | **cancellations_rows** | 9,288 | Rows with `InvoiceNo LIKE 'C%'` (explicit cancellations). These are excluded because they are reversals, not customer activity. |
-- MAGIC | **parsable_date**   | 541,909 | All rows have a parsable `InvoiceDate`. No rows lost here (thanks to robust multi-pattern parsing). |
-- MAGIC | **survive_all_rules** | 397,924 | Final Silver row count after applying *all rules simultaneously*. This is ~73% of Bronze. The remaining ~27% of rows were dropped because they violated at least one rule (no customer ID, non-positive quantity, or cancellation). |
-- MAGIC
-- MAGIC ### Key Interpretation
-- MAGIC - The **largest data loss** is from missing `CustomerID` (~135k rows, 25%).  
-- MAGIC - **Returns & cancellations** account for ~20k rows.  
-- MAGIC - After applying all rules, **397,924 rows** survive into Silver.  
-- MAGIC - This filtered dataset represents **genuine, attributable, positive customer activity**, making it suitable for **cohorting and retention analysis**.
-- MAGIC
-- MAGIC

-- COMMAND ----------

-- MAGIC %md
-- MAGIC #### Build Silver (typed + filtered + enriched)
-- MAGIC   - we parse first, then filter once in the final SELECT. This keeps logic readable and easy to unit-test.

-- COMMAND ----------

-- Rebuild for idempotency during development
DROP TABLE IF EXISTS silver_transactions;

CREATE TABLE silver_transactions
USING DELTA AS
WITH src AS (
  SELECT
    InvoiceNo,
    StockCode,
    Description,
    TRIM(Quantity)    AS Quantity_raw,
    TRIM(UnitPrice)   AS UnitPrice_raw,
    TRIM(CustomerID)  AS CustomerID_raw,
    TRIM(InvoiceDate) AS InvoiceDate_raw,
    Country
  FROM bronze_transactions
),
typed AS (
  SELECT
    InvoiceNo,
    StockCode,
    Description,
    TRY_CAST(NULLIF(Quantity_raw,  '') AS INT)             AS Quantity_i,
    TRY_CAST(NULLIF(UnitPrice_raw, '') AS DECIMAL(18,4))   AS UnitPrice_d,
    NULLIF(CustomerID_raw, '')                             AS CustomerID_s,
    -- tokens to disambiguate  (Databricks SQL split is 1-indexed)
    TRY_CAST(element_at(split(InvoiceDate_raw, '/'), 1) AS INT) AS t1,
    InvoiceDate_raw,
    Country
  FROM src
),
parsed AS (
  SELECT
    InvoiceNo,
    StockCode,
    Description,
    Quantity_i,
    UnitPrice_d,
    CustomerID_s,
    Country,
    -- Prefer M/d; fall back to d/M only when first token can't be a month (>12).
    COALESCE(
      CASE
        WHEN t1 > 12 THEN TRY_TO_TIMESTAMP(InvoiceDate_raw, 'd/M/yyyy H:mm')
        ELSE             TRY_TO_TIMESTAMP(InvoiceDate_raw, 'M/d/yyyy H:mm')
      END,
      TRY_TO_TIMESTAMP(InvoiceDate_raw, 'yyyy-MM-dd HH:mm:ss'),
      TRY_TO_TIMESTAMP(InvoiceDate_raw)   -- final safety
    ) AS Invoice_ts
  FROM typed
)
SELECT
  InvoiceNo,
  StockCode,
  Description,
  Quantity_i                                               AS Quantity,        -- INT
  Invoice_ts                                               AS InvoiceDate,     -- TIMESTAMP
  UnitPrice_d                                              AS UnitPrice,       -- DECIMAL(18,4)
  CustomerID_s                                             AS CustomerID,      -- STRING id
  Country,
  CAST(Quantity_i * UnitPrice_d AS DECIMAL(18,4))          AS LineAmount,
  DATE_TRUNC('month', Invoice_ts)                          AS ActivityMonth
FROM parsed
WHERE
  CustomerID_s IS NOT NULL          -- keep known customers
  AND Quantity_i > 0                -- exclude returns/zero
  AND Invoice_ts IS NOT NULL        -- must be placeable in time
  AND InvoiceNo NOT LIKE 'C%';      -- exclude cancellations

-- COMMAND ----------

-- MAGIC %md
-- MAGIC ## Why the UI Shows “0 affected / 0 inserted rows” after building Silver
-- MAGIC We build the Silver table with **CTAS** (`CREATE TABLE … AS SELECT …`).  
-- MAGIC CTAS creates a *new* table from a SELECT in one shot. Because it’s a **DDL** operation, Databricks/Spark does **not** populate the per-statement metrics you might see for DML (e.g., `num_inserted_rows`, `num_affected_rows`). The result panel may even say “No rows returned.” That’s expected.
-- MAGIC
-- MAGIC ### What’s happening technically
-- MAGIC - **CTAS = DDL** (define + populate a new table atomically).
-- MAGIC - DDL statements typically **don’t return row-count metrics**.
-- MAGIC - Metrics like `num_inserted_rows` are emitted by **DML** (e.g., `INSERT INTO`, `MERGE`, `UPDATE`, `DELETE`) against an existing table.

-- COMMAND ----------

USE CATALOG workspace;
USE SCHEMA online_retail;

-- 1) Row count (should be ~397,924)
SELECT COUNT(*) AS silver_rows FROM silver_transactions;

-- 2) Timestamp sanity
SELECT
  MIN(InvoiceDate)   AS min_ts,
  MAX(InvoiceDate)   AS max_ts,
  MIN(ActivityMonth) AS min_month,
  MAX(ActivityMonth) AS max_month
FROM silver_transactions;

-- Expect: min_month = 2010-12-01, max_month = 2011-12-01

-- 3) Make sure nothing earlier than Dec-2010 remains
SELECT COUNT(*) AS rows_before_2010_12
FROM silver_transactions
WHERE ActivityMonth < DATE '2010-12-01';

-- 4) First few months’ distribution (helps eyeball)
SELECT ActivityMonth, COUNT(*) AS rows
FROM silver_transactions
GROUP BY ActivityMonth
ORDER BY ActivityMonth
LIMIT 10;

-- COMMAND ----------

-- Verify the table actually has data
SELECT COUNT(*) AS silver_rows FROM silver_transactions;

-- COMMAND ----------

-- MAGIC %md
-- MAGIC #### QA checks (post-build):
-- MAGIC   - prove the table is usable before you move on to Gold.

-- COMMAND ----------

-- Expect this ≈ survive_all_rules from diagnostics
SELECT COUNT(*) AS silver_rows FROM silver_transactions;

-- Schema/types review
DESCRIBE TABLE silver_transactions;

-- Spot-check derived fields
SELECT InvoiceNo, CustomerID, InvoiceDate, ActivityMonth, Quantity, UnitPrice, LineAmount
FROM silver_transactions
ORDER BY InvoiceDate
LIMIT 20;

-- Sanity: any negative or zero quantities remain?
SELECT COUNT(*) AS bad_qty FROM silver_transactions WHERE Quantity <= 0;

-- Sanity: any cancellations slipped through?
SELECT COUNT(*) AS cancel_like FROM silver_transactions WHERE InvoiceNo LIKE 'C%';

-- COMMAND ----------

-- MAGIC %md
-- MAGIC ### Data contracts
-- MAGIC   - communicates expectations to anyone loading/updating Silver in the future.

-- COMMAND ----------

ALTER TABLE silver_transactions
  ADD CONSTRAINT qty_positive CHECK (Quantity > 0);

ALTER TABLE silver_transactions
  ADD CONSTRAINT unitprice_nonneg CHECK (UnitPrice >= 0);

-- COMMAND ----------

-- MAGIC %md
-- MAGIC #### Performance hygiene
-- MAGIC   - Keeps queries snappy for Gold and BI.

-- COMMAND ----------

-- Compact many small files into fewer large ones (if needed)
OPTIMIZE silver_transactions
ZORDER BY (ActivityMonth, CustomerID);

-- COMMAND ----------

-- MAGIC %md
-- MAGIC ####Convenience view
-- MAGIC   - Lets downstream users query a stable name even if you rebuild the table.

-- COMMAND ----------

CREATE OR REPLACE VIEW v_silver_transactions AS
SELECT * FROM silver_transactions;

-- COMMAND ----------

-- MAGIC %md
-- MAGIC # Silver Layer – Assumptions, Tradeoffs, and Knobs
-- MAGIC
-- MAGIC ## Assumptions, Tradeoffs, and “Knobs”
-- MAGIC
-- MAGIC - **Keep unknown CustomerID?**  
-- MAGIC   We **exclude** rows with missing `CustomerID` for retention/cohort analysis, because those rows cannot be tied back to a customer lifecycle.  
-- MAGIC
-- MAGIC - **Returns & cancellations**  
-- MAGIC   We **exclude** them from “active usage” because retention analysis should measure *positive activity*.  
-- MAGIC
-- MAGIC - **Time parsing**  
-- MAGIC   We currently support both **UK** (`d/M/yyyy H:mm`) and **US** (`M/d/yyyy H:mm`) formats found in the Kaggle dataset.  
-- MAGIC
-- MAGIC - **Types**  
-- MAGIC   We cast `UnitPrice` and `LineAmount` to `DECIMAL(18,4)`. This gives safe precision for currency math in most retail datasets.  
-- MAGIC
-- MAGIC - **Idempotency**  
-- MAGIC   For simplicity in this notebook, we use:  
-- MAGIC   ```sql
-- MAGIC   DROP TABLE IF EXISTS silver_transactions;
-- MAGIC   CREATE TABLE silver_transactions AS SELECT ...

-- COMMAND ----------

