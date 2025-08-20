# 📊 Online Retail Cohort & Retention Analytics

## Elevator Pitch
I built an end-to-end analytics project that ingests raw ecommerce orders, cleans and models them in **Databricks (Bronze → Silver → Gold)**, and produces **customer cohort & retention analytics** visualized in **Tableau**.  

**Why it matters:** This project shows how to turn messy transactional data into a **single source of truth** that executives can use to track growth, customer retention, and revenue durability.  

**Key Deliverables**
- Cleaned transaction pipeline with data quality rules & contracts  
- Monthly business KPIs (revenue, orders, active customers, transactions)  
- Cohort heatmaps & retention curves (customer & revenue retention)  
- Interactive Tableau dashboards for executive decision-making

---

## 🔗 Live Dashboards

**Live version:**  

[Dashboard 1: Business Performance Dashboard – Revenue, Customers & Transactions](https://public.tableau.com/app/profile/sailesh.dwivedy1532/viz/Online_Retail_Cohorts_Public_17555777936280/CustomerRetentionBehaviorDashboard) ·

[![Dashboard 1: Business Performance Dashboard – Revenue, Customers & Transactions](tableau/screenshots/dashboard1.png)](https://public.tableau.com/app/profile/sailesh.dwivedy1532/viz/Online_Retail_Cohorts_Public_17555777936280/CustomerRetentionBehaviorDashboard)

---

[Dashboard 2: Customer Retention & Behavior Dashboard – Cohorts, Mix & Revenue](https://public.tableau.com/app/profile/sailesh.dwivedy1532/viz/Online_Retail_Cohorts_Public_17555777936280/CustomerRetentionBehaviorDashboard)

[![Dashboard 2: Customer Retention & Behavior Dashboard – Cohorts, Mix & Revenue](tableau/screenshots/dashboard2.png)](https://public.tableau.com/app/profile/sailesh.dwivedy1532/viz/Online_Retail_Cohorts_Public_17555777936280/CustomerRetentionBehaviorDashboard)

---

## Overview
This project demonstrates how to build a **full-stack analytics pipeline** on **Databricks** using the **Medallion architecture** (Bronze → Silver → Gold).  
It ingests raw ecommerce orders, models a clean single source of truth, and produces **customer cohort, retention, and revenue durability analytics** visualized in **Tableau**.  

**Goal**: Provide business users with monthly KPIs, customer lifecycle retention heatmaps, and revenue retention curves — answering:  
- *Are we growing?*  
- *Do customers stick around?*  
- *How durable is our revenue?*  

---

## Architecture

```mermaid
flowchart LR
  A[Raw CSV Orders] -->|COPY INTO| B[Bronze: Raw Delta Table]
  B -->|Parsing + Business Rules| C[Silver: Clean Transactions]
  C --> D1[Gold KPIs]
  C --> D2[Customer-Month Fact]
  D2 --> D3[Cohort Activity]
  D2 --> D4[Retention Views]
  C --> D5[Cohort Revenue]
  D5 --> D6[Revenue Retention Views]
  D1 & D4 & D6 --> E[📊 Tableau Dashboards]
````

* **Bronze**: Raw ingestion, all columns as strings.
* **Silver**: Typed + filtered data (only genuine, attributable activity).
* **Gold**: Cohort assignment, monthly KPIs, customer–month facts, cohort retention & revenue retention.

---

## Dataset

[Kaggle – Online Retail Dataset](https://www.kaggle.com/datasets/hellbuoy/online-retail)
Columns: `InvoiceNo, StockCode, Description, Quantity, InvoiceDate, UnitPrice, CustomerID, Country`

⚠️ **Note**: Raw data is **not included** in this repo. Place the CSV in a Databricks Unity Catalog Volume or local path and update the COPY INTO path in `sql/01_bronze.sql`.

---

## Project

### 1. Data Engineering

* **Bronze → Silver**: Robust typing, tolerant date parsing, application of business rules:

  * Must have `CustomerID`
  * `Quantity > 0`
  * Exclude cancellations (`InvoiceNo LIKE 'C%'`)

* **Silver → Gold**:

  * Cohort assignment (first purchase month per customer)
  * Monthly KPIs (transactions, revenue, active customers, AOV, ARPC)
  * Cohort retention % and weighted overall retention
  * Revenue retention % per cohort

## Link to my executed files of Bronze, Silver and Gold Layers:
[📊 SQL files in HTML View](./sql/HTML_Files).


### 2. Analytics

* **Dashboard 1: Business Performance Dashboard – Revenue, Customers & Transactions**

  * Monthly revenue & active customers
  * Monthly transactions
  * Avg revenue per customer (AOV)
  * Monthly metrics crosstab

* **Dashboard 2: Customer Retention & Behavior Dashboard – Cohorts, Mix & Revenue**

  * Cohort retention heatmap
  * Overall retention curve
  * Customer mix trend (new, retained, returning)
  * Revenue mix trend (new, retained, returning)

## 📷 Detailed Plot Explanations
For a **plot-by-plot breakdown** (with individual screenshots and detailed inferences for each chart),  
see [📊 Plot-Level README](./docs/Plot_Inference.md).

### 3. QA / Data Contracts

* Silver row count ≈ 398k (73% of Bronze after rules)
* Gold revenue reconciles exactly with Silver revenue
* Retention% always ∈ \[0,1], M0 = 1.0 for all cohorts
* Data contracts: `CHECK (Quantity > 0)`, `CHECK (UnitPrice >= 0)`

---

## Repo Structure

```
online-retail-cohorts/
├─ sql/
│  ├─ 01_bronze.sql
│  ├─ 02_silver.sql
│  ├─ 03_gold.sql
├─ tableau/
│  └─ screenshots/         # preview images
├─ docs/
│  ├─ architecture.md
│  ├─ plot_Inference.md
│  └─ images/
│     └─ medallion_diagram.png
└─ README.md
```

---

## How to Run

1. Databricks Tables:

   * Run `sql/01_bronze.sql` → creates & loads `bronze_transactions`
   * Run `sql/02_silver.sql` → creates `silver_transactions` with rules & enrichments
   * Run `sql/03_gold.sql` → builds gold KPIs, cohort tables, and BI views

2. Tableau Plots for the Gold views:

   * `v_monthly_kpis`
   * `v_cohort_retention`
   * `v_overall_retention`
   * `v_cohort_revenue_retention`

---

## Tableau Dashboards

📊 **Dashboard 1: Business Performance Dashboard – Revenue, Customers & Transactions**
**Plots:**

* Monthly Revenue & Active Customers Trend
* Monthly Transactions Trend
* Avg Revenue per Customer
* Monthly Metrics Crosstab

**Inference:**
Overall revenue growth closely tracks the increase in active customers and transactions, showing that growth is driven by volume rather than higher ticket size. AOV dipped mid-year but recovered strongly toward year-end, with December revenue spikes reflecting seasonal/holiday effects.

---

📊 **Dashboard 2: Customer Retention & Behavior Dashboard – Cohorts, Mix & Revenue**
**Plots:**

* Cohort Retention Heatmap
* Overall Retention Curve
* Customer Mix Trend (New, Retained, Returning)
* Revenue Mix Trend (New, Retained, Returning)

**Inference:**
Most cohorts experience sharp drop-off after month 1 (retention falls to \~20–30%), but a small loyal base stabilizes over time. Returning customers dominate both customer counts and revenue contribution, while retained customers remain a small slice — highlighting strong reactivation but weak continuous loyalty.

---

## Detailed Inference by Plot

### Dashboard 1: Business Performance

* **Monthly Revenue & Active Customers Trend**
  Revenue and distinct customers move together; growth is mainly driven by customer acquisition rather than larger order sizes. Peaks in late 2011 suggest holiday/seasonal effects.

* **Monthly Transactions Trend**
  Transaction volume grows steadily with a spike late in 2011, confirming that revenue growth is tightly linked to increased purchasing activity.

* **Avg Revenue per Customer (AOV)**
  Average spend per customer dipped mid-year but rebounded strongly by year-end, indicating improved customer quality and holiday-driven spending.

* **Monthly Metrics Crosstab**
  Provides exact figures confirming visual trends — growth is driven by more customers and transactions, alongside higher spend per customer later in the year.

---

### Dashboard 2: Customer Retention & Behavior

* **Cohort Retention Heatmap**
  Customers churn rapidly after month 1; retention stabilizes around 20–30% by later months. Highlights need for better onboarding and early engagement.

* **Overall Retention Curve**
  Retention falls steeply to \~20% after the first month, then stabilizes. Survivors form a loyal base, but first-month churn is the biggest leakage point.

* **Customer Mix Trend**
  Returning customers become the largest group over time, while retained customers stay minimal. The business relies on reactivating lapsed customers more than keeping continuous loyal ones.

* **Revenue Mix Trend**
  Returning customers generate the majority of revenue, while retained customers contribute the least. Growth spikes are mostly due to reactivation rather than sustained retention.

