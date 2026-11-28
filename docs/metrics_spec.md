# Cymbal Pets — Standardized KPI & Metrics Specification

## 1. Purpose & Data Sources

This specification standardizes all core commercial KPIs for **Cymbal Pets** across its distributed Google Cloud analytics stack so that BigQuery, Cloud SQL, GCS, dbt marts, and BI dashboards share a single source of truth.

| Source System | Resource | Grain / Role | Observed Coverage |
| :--- | :--- | :--- | :--- |
| **BigQuery** | `silver-spark-516108-i6.cymbal_pets.orders` | 1 row per `order_id` (`1,970,000` rows) | `2023-01-02` – `2025-02-16` |
| **BigQuery** | `silver-spark-516108-i6.cymbal_pets.order_items` | 1 row per `order_item_id` (`4,366,985` rows); `price` = net line total after discounts | `2023-01-02` – `2025-02-16` |
| **Cloud SQL (PostgreSQL 15.19)** | `cymbal-pets-ops.cymbal_pets_ops.public.customers` | 1 row per `customer_id` (`92,000` `Individual` [`1`–`92,000`]; `100` `Business` [`100,001`–`100,100`]) | Signups `2023-01-03` – `2025-01-28` |
| **Cloud Storage (GCS)** | `gs://silver-spark-516108-i6-cymbal-pets-raw/promo_events.json` | 3 promotional campaigns (`PETSUMMER15`, `BIGORDER25`, `LOYAL10`) | `2024-06-01` – `2025-01-31` |

### Cross-Source Logical Keys
* `cymbal_pets.orders.order_id` $\leftrightarrow$ `cymbal_pets.order_items.order_id` (BigQuery 1:N)
* `cymbal_pets.orders.customer_id` $\leftrightarrow$ `public.customers.customer_id` (BigQuery $\leftrightarrow$ Cloud SQL logical FK; `orders.customer_id` is nullable)
* `UPPER(TRIM(cymbal_pets.orders.promo_code))` $\leftrightarrow$ `UPPER(TRIM(promo_events.promo_code))` (BigQuery $\leftrightarrow$ GCS; deduplicated 1:1 via `QUALIFY ROW_NUMBER()` prior to join)

---

## 2. Standardized Core KPI Definitions

All formulas operate on the deduplicated, order-grain fact table `fct_customer_orders` (1 row per `order_id`, where `order_total = SUM(order_items.price)`).

| KPI Name | MetricFlow ID | Numerator | Denominator | Segment Filter | Empirical Baseline (`2023-01` – `2025-02`) |
| :--- | :--- | :--- | :--- | :--- | ---: |
| **Net Revenue** | `overall_revenue` | $\sum \text{order\_total}$ | — | All valid orders | **\$216,079,820.13** |
| **Retail Net Revenue** | `retail_revenue` | $\sum \text{order\_total}$ | — | `is_b2b_order = FALSE` | **\$214,186,852.77** |
| **B2B Net Revenue** | `b2b_revenue` | $\sum \text{order\_total}$ | — | `is_b2b_order = TRUE` | **\$1,892,967.36** |
| **Blended AOV** | `overall_aov` | $\sum \text{order\_total}$ | $\text{COUNT}(\text{DISTINCT } \text{order\_id})$ | All valid orders | **\$109.69** |
| **Retail AOV** *(Primary KPI)* | `retail_aov` | $\sum \text{order\_total}$ (`B2C`) | $\text{COUNT}(\text{DISTINCT } \text{order\_id})$ (`B2C`) | `is_b2b_order = FALSE` | **\$110.12** |
| **B2B Wholesale AOV** | `b2b_aov` | $\sum \text{order\_total}$ (`B2B`) | $\text{COUNT}(\text{DISTINCT } \text{order\_id})$ (`B2B`) | `is_b2b_order = TRUE` | **\$75.72** |
| **B2B Order Share (%)** | — | $\text{COUNT}(\text{order\_id} \mid \text{is\_b2b\_order})$ | $\text{COUNT}(\text{order\_id})$ | All valid orders | **1.27%** (25,000 / 1,970,000) |
| **B2C Order Share (%)** | — | $\text{COUNT}(\text{order\_id} \mid \neg \text{is\_b2b\_order})$ | $\text{COUNT}(\text{order\_id})$ | All valid orders | **98.73%** (1,945,000 / 1,970,000) |
| **B2B Revenue Share (%)** | — | $\sum \text{order\_total}$ (`B2B`) | $\sum \text{order\_total}$ (All) | All valid orders | **0.88%** |
| **B2C Revenue Share (%)** | — | $\sum \text{order\_total}$ (`B2C`) | $\sum \text{order\_total}$ (All) | All valid orders | **99.12%** |
| **Overall Promo Rate (%)** | — | $\text{COUNT}(\text{order\_id} \mid \text{promo\_code IS NOT NULL})$ | $\text{COUNT}(\text{order\_id})$ | All valid orders | **1.16%** (22,919 / 1,970,000) |
| **B2B Promo Rate (%)** | — | $\text{COUNT}(\text{order\_id} \mid \text{is\_b2b\_order} \land \text{promo\_code IS NOT NULL})$ | $\text{COUNT}(\text{order\_id} \mid \text{is\_b2b\_order})$ | `is_b2b_order = TRUE` | **91.68%** (22,919 / 25,000) |
| **Jan 2025 Promo Rate (%)** | — | $\text{COUNT}(\text{order\_id} \mid \text{promo\_code IS NOT NULL})$ | $\text{COUNT}(\text{order\_id})$ | `order_date` in Jan 2025 | **18.87%** (22,919 / 121,439) |

---

## 3. Cross-Source Reconciliation Summary

| Check | BigQuery (`cymbal_pets`) | Cloud SQL (`cymbal_pets_ops`) | GCS (`promo_events.json`) | Reconciliation Status |
| :--- | :--- | :--- | :--- | :--- |
| **Order Count & Uniqueness** | `1,970,000` rows = `1,970,000` distinct `order_id` | — | — | **PASS (0 duplicates)** |
| **Revenue Parity (Items vs Mart)** | `order_items` sum = `\$216,079,820.13`; Mart sum = `\$216,079,820.13` | — | — | **PASS (0.00 variance)** |
| **B2B Customer Mapping** | `25,000` `B2B-Wholesale` orders from `100` customers (`100,001`–`100,100`) | `100` `Business` accounts (`100,001`–`100,100`) | `PROMO-B2BWHOLESALE` (`target_segment: B2B`) | **PASS (100% 1:1 match)** |
| **B2C Customer Mapping** | `1,945,000` `Online`/`Offline` orders from `92,000` customers (`1`–`92,000`) | `92,000` `Individual` accounts (`1`–`92,000`) | `PETSUMMER15`, `LOYAL10` | **PASS (100% 1:1 match)** |
| **Promo Code Attribution** | `22,919` orders with `promo_code = 'BIGORDER25'` (`2025-01-01`–`2025-01-31`) | `100` `Business` accounts | `BIGORDER25` (`25%` off, `min_order_quantity: 2`, active Jan 2025) | **PASS (100% attributed)** |

---

## 4. BigQuery SQL Optimization Rules Enforced
1. **No `SELECT *`:** Every CTE and final projection selects only required columns.
2. **Early Predicate Pushdown:** Filter `order_date`, `order_id IS NOT NULL`, `quantity > 0`, and `price >= 0` in base CTEs before any joins.
3. **Early Aggregation & Pre-Join Deduplication:** Aggregate `order_items` to `order_id` grain and deduplicate `promo_events` via `QUALIFY ROW_NUMBER() = 1` before joining to `orders`.
4. **Physical Partitioning & Clustering:** Materialize `fct_customer_orders` as an `incremental` (`merge`) table partitioned by `order_date` (day) and clustered by `is_b2b_order`, `order_type`, `customer_id`.
