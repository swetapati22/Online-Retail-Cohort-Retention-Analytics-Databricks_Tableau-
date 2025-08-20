# 📊 Online Retail Analytics – Plot-Level Insights

## Dashboards

### Dashboard 1: Business Performance – Revenue, Customers & Transactions  
![Dashboard 1](../tableau/screenshots/dashboard1.png)

**Plots included:**  
- Monthly Revenue & Active Customers Trend  
- Monthly Transactions Trend  
- Avg Revenue per Customer (AOV)  
- Monthly Metrics Crosstab  

**Inference (2–3 lines):**  
Revenue growth tracks closely with active customers and transaction volume, showing dependence on customer acquisition. Average revenue per customer dipped mid-year but recovered strongly in Q4, with December peaks reflecting seasonal promotions.

---

### Dashboard 2: Customer Retention & Behavior – Cohorts, Mix & Revenue  
![Dashboard 2](../tableau/screenshots/dashboard2.png)

**Plots included:**  
- Cohort Retention Heatmap  
- Overall Retention Curve  
- Customer Mix Trend (New vs Retained vs Returning)  
- Revenue Mix Trend (New vs Retained vs Returning)  

**Inference (2–3 lines):**  
Most customers churn after the first month, stabilizing around 20–30% long-term retention. Returning customers dominate both customer counts and revenue contribution, while continuously retained customers remain a small slice — highlighting reliance on reactivation campaigns.

---

## 📊 Detailed Plot Insights

### 1. Monthly Revenue & Active Customers Trend  
![Monthly Revenue & Customers](../tableau/screenshots/d1_p1_revenue_customers.png)  

**Description:**  
Compares total monthly revenue against distinct active customers.  

**Inferences:**  
- Revenue rises and falls in lockstep with customer count → acquisition drives topline growth.  
- Seasonal peaks in late 2011 reflect holiday campaigns.  
- Sharp drop in last month is incomplete data, not performance decline.  

---

### 2. Monthly Transactions Trend  
![Transactions](../tableau/screenshots/d1_p2_transactions.png)  

**Description:**  
Tracks the number of monthly transactions to measure purchasing activity.  

**Inferences:**  
- Early 2011 fluctuates before stabilizing into growth.  
- Clear spikes in Oct–Nov 2011 → holiday-driven demand.  
- Confirms transactions are the main driver of revenue trends.  

---

### 3. Avg Revenue per Customer (AOV)  
![AOV](../tableau/screenshots/d1_p3_aov.png)  

**Description:**  
Measures the average spend per active customer per month.  

**Inferences:**  
- Early 2011 dip shows weaker customer quality.  
- Steady recovery through mid–late 2011.  
- December peak highlights holiday-driven spending.  

---

### 4. Monthly Metrics – Crosstab  
![Crosstab](../tableau/screenshots/d1_p4_crosstab.png)  

**Description:**  
Tabular view of KPIs: revenue, transactions, distinct customers, AOV.  

**Inferences:**  
- Confirms chart insights with precise numbers.  
- Growth driven by more customers + higher AOV.  
- October–November 2011 show strongest combined performance.  

---

### 5. Cohort Retention Heatmap  
![Cohort Heatmap](../tableau/screenshots/d2_p1_cohort_heatmap.png)  

**Description:**  
Visualizes customer retention by cohort month across subsequent months.  

**Inferences:**  
- Retention drops to ~20–30% after month 1.  
- Small loyal group stabilizes beyond month 2.  
- Seasonal cohorts (e.g., December) retain slightly better.  
- Biggest improvement opportunity: first-month churn reduction.  

---

### 6. Overall Retention Curve  
![Retention Curve](../tableau/screenshots/d2_p2_overall_retention.png)  

**Description:**  
Aggregated survival curve of customer retention across all cohorts.  

**Inferences:**  
- ~80% churn risk after first month.  
- Stabilizes at ~25% long-term retention.  
- Slight uptick at month 11 → seasonal reactivation effect.  
- Reinforces need for onboarding & early engagement.  

---

### 7. Customer Mix Trend (New vs Returning vs Retained)  
![Customer Mix](../tableau/screenshots/d2_p3_customer_mix.png)  

**Description:**  
Breaks down the monthly customer base into New, Retained, and Returning customers.  

**Inferences:**  
- Returning customers dominate later periods → reactivation > continuous loyalty.  
- Retained customers consistently the smallest group.  
- Acquisition spikes (Dec 2010, Oct 2011) drive short-lived bursts of New customers.  
- Suggests churn–return cycle, not strong ongoing stickiness.  

---

### 8. Revenue Mix Trend (New vs Returning vs Retained)  
![Revenue Mix](../tableau/screenshots/d2_p4_revenue_mix.png)  

**Description:**  
Shows revenue contributions by customer type over time.  

**Inferences:**  
- Returning customers contribute majority of revenue.  
- Retained customers have minimal revenue share despite loyalty.  
- Revenue spikes in Q4 2011 mostly from reactivated customers.  
- Highlights reliance on reactivation, potential to grow via continuous retention.  

---

## Summary of Plot Learnings
- **Performance Dashboard** → What’s happening?  
  - Growth driven by customer acquisition, transaction volume, and rising AOV.  

- **Retention Dashboard** → Why is it happening?  
  - Most customers churn early; returning customers are the backbone of revenue.  

Together, these plots explain both **business growth drivers** and **customer retention challenges**, offering actionable insights for long-term sustainability.  