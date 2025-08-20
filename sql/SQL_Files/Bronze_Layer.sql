-- Databricks notebook source
-- MAGIC %md
-- MAGIC Bronze Layer - Data Loading

-- COMMAND ----------

-- MAGIC %md
-- MAGIC - Keeps all project tables organized under workspace.online_retail.
-- MAGIC - Separates Bronze, Silver, Gold tables from other projects.
-- MAGIC - Run once per session, before creating tables.

-- COMMAND ----------

USE CATALOG workspace;

-- COMMAND ----------

-- 2) Creating a schema for this project if it doesn’t exist
CREATE SCHEMA IF NOT EXISTS online_retail;

-- 3) Switching into the schema
USE SCHEMA online_retail;

-- COMMAND ----------

-- MAGIC %md
-- MAGIC - Ensures that we don’t get errors like “table already exists”.
-- MAGIC - Only needed if iterating or re-running your pipeline.

-- COMMAND ----------

-- Cleaning up any old objects from previous runs
DROP VIEW  IF EXISTS bronze_transactions;
DROP TABLE IF EXISTS bronze_transactions;

-- COMMAND ----------

-- MAGIC %md
-- MAGIC - Defines the raw schema.
-- MAGIC - All fields as STRING → this preserves the raw data “as-is” (true Bronze layer principle).
-- MAGIC - Using USING DELTA means the data is stored in Databricks’ native Delta format (faster, transactional).

-- COMMAND ----------

-- Create Empty Bronze Delta Table
CREATE TABLE bronze_transactions (
  InvoiceNo   STRING,
  StockCode   STRING,
  Description STRING,
  Quantity    STRING,
  InvoiceDate STRING,
  UnitPrice   STRING,
  CustomerID  STRING,
  Country     STRING
) USING DELTA;

-- COMMAND ----------

-- MAGIC %md
-- MAGIC - Actually ingests the raw CSV into the Bronze Delta table.
-- MAGIC - COPY INTO is safe and idempotent → if add new files later, it only loads those.
-- MAGIC - Path uses /Volumes/... because your file is in a Unity Catalog Volume.
-- MAGIC - This is the execution block you re-run if new data arrives.

-- COMMAND ----------

-- Load Data from CSV into Bronze
COPY INTO bronze_transactions
FROM '/Volumes/workspace/default/online_retail/data.csv'
FILEFORMAT = CSV
FORMAT_OPTIONS ('header' = 'true');

-- COMMAND ----------

-- MAGIC %md
-- MAGIC - Validates that the data was ingested correctly.
-- MAGIC - Confirms the column names & raw types.
-- MAGIC - This is just a check block, run after load.

-- COMMAND ----------

-- Sanity Check & Schema Check:
-- Peek at data
SELECT * FROM bronze_transactions LIMIT 10;

-- Inspect table structure
DESCRIBE TABLE bronze_transactions;

-- COMMAND ----------

