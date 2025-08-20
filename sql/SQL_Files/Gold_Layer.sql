-- Databricks notebook source
-- MAGIC %md
-- MAGIC # 03_gold_cohort_retention.sql
-- MAGIC
-- MAGIC **Purpose**  
-- MAGIC Transform Silver into **business-ready Gold models** for churn/retention analysis and Tableau:
-- MAGIC - Cohort dimension (first purchase month)
-- MAGIC - Monthly activity facts
-- MAGIC - Customer–month activity table
-- MAGIC - Cohort activity counts
-- MAGIC - Customer retention % (heatmap + line)
-- MAGIC - Revenue by cohort + revenue retention %
-- MAGIC
-- MAGIC **Inputs**  
-- MAGIC - `workspace.online_retail.silver_transactions`
-- MAGIC
-- MAGIC **Design principles**
-- MAGIC - Deterministic month math (we cohort by `ActivityMonth`, the first day of month)
-- MAGIC - Views for Tableau (stable names, minimal logic in BI)
-- MAGIC - Weighted “overall” retention across cohorts

-- COMMAND ----------

-- Session

USE CATALOG workspace;
USE SCHEMA online_retail;

-- COMMAND ----------

-- MAGIC %md
-- MAGIC #### 1. Cohort Dimension
-- MAGIC
-- MAGIC - A customer’s cohort is the first month they made a qualifying purchase (per Silver rules). We use MIN(ActivityMonth) to assign cohort_month.
-- MAGIC - This is the anchor for retention: all later activity is measured relative to this month.

-- COMMAND ----------

DROP TABLE IF EXISTS gold_customer_cohort;

CREATE TABLE gold_customer_cohort
USING DELTA AS
SELECT
  CustomerID,
  MIN(ActivityMonth) AS cohort_month
FROM silver_transactions
GROUP BY CustomerID;

-- COMMAND ----------

-- QA
SELECT COUNT(*) AS customers, MIN(cohort_month) AS first, MAX(cohort_month) AS last
FROM gold_customer_cohort;

-- COMMAND ----------

-- MAGIC %md
-- MAGIC #### 2. Cohort Size by Month

-- COMMAND ----------

-- Cohort size by month (helps eyeball distribution)
SELECT cohort_month, COUNT(*) AS cohort_size
FROM gold_customer_cohort
GROUP BY cohort_month
ORDER BY cohort_month;

-- COMMAND ----------

-- Sanity: no duplicates
SELECT CustomerID, COUNT(*) c
FROM gold_customer_cohort
GROUP BY CustomerID
HAVING c > 1;   -- expect 0 rows

-- COMMAND ----------

-- Every Silver customer must have exactly one cohort row (should be 0)
SELECT s.CustomerID
FROM (SELECT DISTINCT CustomerID FROM silver_transactions) s
LEFT ANTI JOIN gold_customer_cohort c USING (CustomerID);

-- COMMAND ----------

-- Sum of cohort sizes should equal total customers (should match 4,339)
SELECT SUM(cohort_size) AS customers_sum
FROM (SELECT cohort_month, COUNT(*) AS cohort_size
      FROM gold_customer_cohort GROUP BY cohort_month);

-- COMMAND ----------

-- MAGIC %md
-- MAGIC #### 3. Monthly Activity (Topline KPIs)
-- MAGIC
-- MAGIC - Logic: Aggregate Silver by month for key metrics (transactions, revenue, distinct customers).
-- MAGIC - This feeds KPI trend lines in Tableau (e.g., revenue and active customer count per month).

-- COMMAND ----------

DROP TABLE IF EXISTS gold_monthly_activity;

CREATE TABLE gold_monthly_activity
USING DELTA AS
SELECT
  CAST(ActivityMonth AS DATE)                AS month,            -- normalize
  COUNT(DISTINCT InvoiceNo)                  AS transactions,     -- orders
  CAST(SUM(LineAmount) AS DECIMAL(18,4))     AS revenue,          -- $
  COUNT(DISTINCT CustomerID)                 AS distinct_customers
FROM silver_transactions
GROUP BY CAST(ActivityMonth AS DATE);

-- QA
SELECT * FROM gold_monthly_activity ORDER BY month LIMIT 15;

-- COMMAND ----------

-- QA
SELECT * FROM gold_monthly_activity
ORDER BY month
LIMIT 12;

-- COMMAND ----------

-- Range & totals
SELECT MIN(month) AS first_month,
       MAX(month) AS last_month,
       SUM(revenue) AS total_revenue,
       SUM(transactions) AS total_txns,
       SUM(distinct_customers) AS total_active_customers
FROM gold_monthly_activity;

-- COMMAND ----------

-- months that exist in gold but not in silver (after normalizing to DATE)
WITH silver_months AS (
  SELECT DISTINCT CAST(ActivityMonth AS DATE) AS month
  FROM silver_transactions
)
SELECT g.month
FROM gold_monthly_activity g
LEFT ANTI JOIN silver_months s USING (month)
ORDER BY g.month;

-- COMMAND ----------

-- Months in Gold should equal distinct ActivityMonth in Silver
SELECT COUNT(*) AS months_in_gold,
       (SELECT COUNT(DISTINCT ActivityMonth) FROM silver_transactions) AS months_in_silver
FROM gold_monthly_activity;


-- COMMAND ----------

-- Revenue reconciliation: Gold sum equals Silver sum
SELECT
  (SELECT CAST(SUM(LineAmount) AS DECIMAL(18,4)) FROM silver_transactions) AS silver_revenue,
  (SELECT CAST(SUM(revenue)    AS DECIMAL(18,4)) FROM gold_monthly_activity) AS gold_revenue;

-- COMMAND ----------

-- Orders reconciliation: sum of monthly orders equals distinct invoices overall
SELECT
  (SELECT COUNT(DISTINCT InvoiceNo) FROM silver_transactions) AS silver_invoices,
  (SELECT SUM(transactions) FROM gold_monthly_activity)       AS gold_invoices_sum;

-- COMMAND ----------

-- MAGIC %md
-- MAGIC - AOV (Avg Order Value)
-- MAGIC
-- MAGIC - Revenue per customer-month 
-- MAGIC   - (This is not per unique customer; it’s per month a customer was active.)

-- COMMAND ----------

-- Derived presentation metrics for BI
CREATE OR REPLACE VIEW v_monthly_kpis AS
SELECT
  month,
  transactions,
  revenue,
  distinct_customers,
  -- Avg Order Value
  CAST(CASE WHEN transactions > 0
       THEN revenue / transactions
       END AS DECIMAL(18,2)) AS aov,
  -- Revenue per customer-month (aka ARPU for the month)
  CAST(CASE WHEN distinct_customers > 0
       THEN revenue / distinct_customers
       END AS DECIMAL(18,2)) AS revenue_per_customer_month
FROM gold_monthly_activity;

-- Quick peek
SELECT * FROM v_monthly_kpis ORDER BY month LIMIT 12;

-- COMMAND ----------

-- overall numbers (across the full period, not per month)
SELECT
  CAST(SUM(revenue)/NULLIF(SUM(transactions),0)        AS DECIMAL(18,2)) AS aov_overall,
  CAST(SUM(revenue)/NULLIF(SUM(distinct_customers),0)  AS DECIMAL(18,2)) AS revenue_per_customer_month_overall
FROM gold_monthly_activity;

-- COMMAND ----------

-- MAGIC %md
-- MAGIC #### 4. Customer–Month Activity (Row per Active Month)
-- MAGIC
-- MAGIC - Logic: For each (CustomerID, ActivityMonth) where the customer purchased ≥ once, join to cohort and compute month_index = months since cohort (0 for the cohort month, 1 for next month, etc.).
-- MAGIC - This normalized shape is the backbone for both customer retention and revenue retention.

-- COMMAND ----------

-- Rebuild with normalized dates to avoid TZ/time-of-day drift
DROP TABLE IF EXISTS gold_customer_months;

CREATE TABLE gold_customer_months
USING DELTA AS
WITH cm AS (
  SELECT DISTINCT
         CustomerID,
         CAST(ActivityMonth AS DATE) AS ActivityMonth   -- date bucket
  FROM silver_transactions
)
SELECT
  cm.CustomerID,
  cm.ActivityMonth,
  CAST(cc.cohort_month AS DATE) AS cohort_month,
  CAST(MONTHS_BETWEEN(cm.ActivityMonth, CAST(cc.cohort_month AS DATE)) AS INT) AS month_index
FROM cm
JOIN gold_customer_cohort cc
  ON cm.CustomerID = cc.CustomerID
WHERE cm.ActivityMonth >= CAST(cc.cohort_month AS DATE);

-- QA: month_index should start at 0 and increase by whole months
SELECT MIN(month_index) AS min_idx, MAX(month_index) AS max_idx FROM gold_customer_months;

-- COMMAND ----------

-- Any outliers left?
SELECT *
FROM gold_customer_months
WHERE month_index > 12
ORDER BY month_index DESC
LIMIT 20;

-- COMMAND ----------

-- MAGIC %md
-- MAGIC #### 6. Cohort Activity (Active Customer Counts)
-- MAGIC
-- MAGIC - Logic: Count active customers for each (cohort_month, month_index).
-- MAGIC - This is the numerator for retention-rate calculations.

-- COMMAND ----------

DROP TABLE IF EXISTS gold_cohort_activity;

CREATE TABLE gold_cohort_activity
USING DELTA AS
SELECT
  cohort_month,
  month_index,
  COUNT(DISTINCT CustomerID) AS active_customers
FROM gold_customer_months
GROUP BY cohort_month, month_index;

-- QA
SELECT * FROM gold_cohort_activity
ORDER BY cohort_month, month_index
LIMIT 50;

-- COMMAND ----------

-- MAGIC %md
-- MAGIC #### 7. Cohort Sizes and Retention:
-- MAGIC
-- MAGIC - Logic: For each cohort, cohort_size = the active_customers at month_index = 0.
-- MAGIC Retention% = active_customers / cohort_size.
-- MAGIC - This view powers the retention heatmap (cohort vs month_index, color = retention_pct) and retention line.

-- COMMAND ----------

-- Cohort retention (%), derived only from gold_cohort_activity
DROP VIEW IF EXISTS v_cohort_retention;

CREATE VIEW v_cohort_retention AS
WITH base AS (
  SELECT
    CAST(cohort_month AS DATE) AS cohort_month,
    month_index,
    active_customers
  FROM gold_cohort_activity
),
first_month AS (
  -- cohort_size = active_customers at M0 (month_index = 0)
  SELECT
    cohort_month,
    MAX(CASE WHEN month_index = 0 THEN active_customers END) AS cohort_size
  FROM base
  GROUP BY cohort_month
)
SELECT
  b.cohort_month,
  b.month_index,
  b.active_customers,
  f.cohort_size,
  CAST(b.active_customers / NULLIF(f.cohort_size, 0) AS DECIMAL(7,4)) AS retention_pct
FROM base b
JOIN first_month f USING (cohort_month);

-- COMMAND ----------

-- M0 should be 1.0000 for every cohort
SELECT cohort_month, retention_pct
FROM v_cohort_retention
WHERE month_index = 0
ORDER BY cohort_month;


-- COMMAND ----------

-- Retention is between 0 and 1
SELECT COUNT(*) AS bad_rows
FROM v_cohort_retention
WHERE retention_pct < 0 OR retention_pct > 1 OR retention_pct IS NULL;

-- COMMAND ----------

-- If above query > 0, then debuging:
SELECT * 
FROM v_cohort_retention
WHERE retention_pct < 0 OR retention_pct > 1 OR retention_pct IS NULL
ORDER BY cohort_month, month_index;

-- COMMAND ----------

-- MAGIC %md
-- MAGIC #### 8. Overall Retention (Weighted Across Cohorts)
-- MAGIC
-- MAGIC - Logic: For each month_index, compute weighted retention =
-- MAGIC SUM(active_customers) / SUM(cohort_size) across cohorts. This is the fairest single line.
-- MAGIC - Gives a clean overall churn/retention line without cohort-size bias.

-- COMMAND ----------

DROP VIEW IF EXISTS v_overall_retention;

CREATE OR REPLACE VIEW v_overall_retention AS
WITH r AS (
  SELECT cohort_month, month_index, active_customers, cohort_size, retention_pct
  FROM v_cohort_retention
),
by_index AS (
  SELECT
    month_index,
    SUM(active_customers) AS active_total,
    SUM(cohort_size)      AS cohort_total
  FROM r
  GROUP BY month_index
),
cohort_counts AS (
  SELECT month_index, COUNT(*) AS cohorts_contributing
  FROM gold_cohort_activity
  GROUP BY month_index
)
SELECT
  b.month_index,
  b.active_total,
  b.cohort_total,
  CASE WHEN b.cohort_total > 0 THEN b.active_total * 1.0 / b.cohort_total END AS overall_retention_pct,
  c.cohorts_contributing
FROM by_index b
LEFT JOIN cohort_counts c USING (month_index)
ORDER BY b.month_index;

-- COMMAND ----------

-- 1) Range check: overall retention must be in [0, 1]
SELECT COUNT(*) AS bad_rows
FROM v_overall_retention
WHERE overall_retention_pct < 0 OR overall_retention_pct > 1 OR overall_retention_pct IS NULL;

-- 2) How many cohorts contribute at each month_index?
-- (Helpful context: later indices have fewer contributing cohorts)
-- 2) Same logic; also show the expected count = total_cohorts - month_index
WITH total AS (
  SELECT COUNT(DISTINCT cohort_month) AS n FROM gold_customer_cohort
)
SELECT
  a.month_index,
  a.cohorts_contributing,
  (t.n - a.month_index) AS expected,
  (a.cohorts_contributing = (t.n - a.month_index)) AS ok
FROM (
  SELECT month_index, COUNT(*) AS cohorts_contributing
  FROM gold_cohort_activity
  GROUP BY month_index
) a
CROSS JOIN total t
ORDER BY a.month_index;

-- COMMAND ----------

-- MAGIC %md
-- MAGIC ### 9. Revenue by Cohort & Revenue Retention
-- MAGIC
-- MAGIC - Logic: Sum revenue by (cohort_month, month_index).
-- MAGIC Revenue retention compares against the cohort’s revenue in month 0.
-- MAGIC - Measures monetization durability of each cohort (not just customer counts).

-- COMMAND ----------

-- Cohort Revenue by month_index (fixed)
DROP TABLE IF EXISTS gold_cohort_revenue;

CREATE TABLE gold_cohort_revenue
USING DELTA AS
WITH tx AS (
  SELECT
    cc.cohort_month,
    CAST(s.ActivityMonth AS DATE) AS activity_month,
    CAST(MONTHS_BETWEEN(CAST(s.ActivityMonth AS DATE), cc.cohort_month) AS INT) AS month_index,
    s.LineAmount
  FROM silver_transactions s
  JOIN gold_customer_cohort cc
    ON s.CustomerID = cc.CustomerID
  WHERE s.ActivityMonth >= cc.cohort_month       -- prevent negative month_index
)
SELECT
  cohort_month,
  activity_month,
  month_index,
  CAST(SUM(LineAmount) AS DECIMAL(18,4)) AS revenue
FROM tx
GROUP BY cohort_month, activity_month, month_index;

-- Revenue retention vs cohort M0 (unchanged)
DROP VIEW IF EXISTS v_cohort_revenue_retention;

CREATE VIEW v_cohort_revenue_retention AS
WITH base AS (
  SELECT cohort_month, month_index, revenue
  FROM gold_cohort_revenue
),
m0 AS (
  SELECT cohort_month,
         MAX(CASE WHEN month_index = 0 THEN revenue END) AS revenue_m0
  FROM base
  GROUP BY cohort_month
)
SELECT
  b.cohort_month,
  b.month_index,
  b.revenue,
  m0.revenue_m0,
  CASE WHEN m0.revenue_m0 > 0
       THEN b.revenue * 1.0 / m0.revenue_m0
       ELSE NULL
  END AS revenue_retention_pct
FROM base b
JOIN m0 USING (cohort_month)
ORDER BY cohort_month, month_index;

-- COMMAND ----------

-- No negative indices
SELECT COUNT(*) AS negatives
FROM gold_cohort_revenue
WHERE month_index < 0;

-- M0 should be 1.0 for every cohort
SELECT cohort_month, revenue_retention_pct
FROM v_cohort_revenue_retention
WHERE month_index = 0
ORDER BY cohort_month;

-- Gold revenue == Silver revenue
SELECT
  CAST((SELECT SUM(revenue)     FROM gold_cohort_revenue) AS DECIMAL(18,4)) AS gold_sum,
  CAST((SELECT SUM(LineAmount)  FROM silver_transactions) AS DECIMAL(18,4)) AS silver_sum;

-- COMMAND ----------

-- MAGIC %md
-- MAGIC #### QA Snippets

-- COMMAND ----------

-- Cohort sizes at month 0
SELECT cohort_month, cohort_size
FROM (
  SELECT cohort_month,
         MAX(CASE WHEN month_index = 0 THEN active_customers END) AS cohort_size
  FROM gold_cohort_activity
  GROUP BY cohort_month
)
ORDER BY cohort_month;

-- Retention snapshot (first 6 months)
SELECT cohort_month, month_index, ROUND(retention_pct, 3) AS retention
FROM v_cohort_retention
WHERE month_index BETWEEN 0 AND 5
ORDER BY cohort_month, month_index;

-- Revenue retention snapshot (first 6 months)
SELECT cohort_month, month_index, revenue, ROUND(revenue_retention_pct, 3) AS rev_ret
FROM v_cohort_revenue_retention
WHERE month_index BETWEEN 0 AND 5
ORDER BY cohort_month, month_index;

-- Overall retention line (first 12 months)
SELECT month_index, ROUND(overall_retention_pct, 3) AS overall_retention
FROM v_overall_retention
WHERE month_index BETWEEN 0 AND 12
ORDER BY month_index;

-- COMMAND ----------

-- MAGIC %md
-- MAGIC # Tableau Mapping (Gold Views)
-- MAGIC
-- MAGIC ## 1) Retention Heatmap
-- MAGIC **Source:** `v_cohort_retention`
-- MAGIC
-- MAGIC - **Rows:** `cohort_month`  (Date → Month)
-- MAGIC - **Columns:** `month_index` (Integer, sort ascending)
-- MAGIC - **Color:** `retention_pct` (Percentage)
-- MAGIC - **Tooltip:** `active_customers`, `cohort_size`, `retention_pct`
-- MAGIC
-- MAGIC ---
-- MAGIC
-- MAGIC ## 2) Retention Line (Overall)
-- MAGIC **Source:** `v_overall_retention`
-- MAGIC
-- MAGIC - **X:** `month_index`
-- MAGIC - **Y:** `overall_retention_pct` (Percentage)
-- MAGIC - **Tooltip:** `active_total`, `cohort_total`, `overall_retention_pct`
-- MAGIC
-- MAGIC **Notes**
-- MAGIC - This is **weighted** across cohorts (`Σ active / Σ cohort_size`), so it’s the fairest single-line view.
-- MAGIC - Add a reference line at months 1, 3, 6, 12 for common milestones.
-- MAGIC
-- MAGIC ---
-- MAGIC
-- MAGIC ## 3) Cohort Revenue Line
-- MAGIC **Source:** `v_cohort_revenue_retention`
-- MAGIC
-- MAGIC - **X:** `month_index`
-- MAGIC - **Y:** `revenue_retention_pct` (Percentage)
-- MAGIC - **Color:** `cohort_month` (or use as a filter to highlight specific cohorts)
-- MAGIC - **Tooltip:** `revenue`, `revenue_m0`, `revenue_retention_pct`
-- MAGIC
-- MAGIC
-- MAGIC ---
-- MAGIC
-- MAGIC ## 4) Monthly KPI Trend
-- MAGIC **Source:** `gold_monthly_activity`
-- MAGIC
-- MAGIC - **X:** `month`
-- MAGIC - **Y:** `revenue`  *(and/or `distinct_customers` as a dual-axis)*
-- MAGIC - **Tooltip:** `transactions`, `revenue`, `distinct_customers`
-- MAGIC
-- MAGIC ---
-- MAGIC
-- MAGIC # Notes & Knobs
-- MAGIC
-- MAGIC ## Month math
-- MAGIC - `ActivityMonth` is truncated to the **first day of each month** in Silver.
-- MAGIC - `month_index` is computed with `MONTHS_BETWEEN(ActivityMonth, cohort_month)` then cast to `INT`, so it’s a **whole number** (0 = cohort month, 1 = +1 month, etc.).
-- MAGIC
-- MAGIC ## Scope
-- MAGIC - All Gold objects are created in:  
-- MAGIC   `workspace.online_retail`  
-- MAGIC   They are accessible from any notebook or BI tool pointing at this catalog/schema.
-- MAGIC
-- MAGIC ## Performance
-- MAGIC If Gold grows, periodically compact & cluster:

-- COMMAND ----------

