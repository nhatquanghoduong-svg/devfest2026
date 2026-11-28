# Cymbal Pets — Deep-Dive Sales Diagnostic Report

## 1. Executive Conclusion (Symptom $\rightarrow$ Segment $\rightarrow$ Evidence $\rightarrow$ Root Cause)

1. **Symptom:** Blended company-wide AOV dropped sharply by **-6.7% MoM** in January 2025—from **\$110.10** (Dec 2024) down to **\$102.74** (Jan 2025)—while total order volume surged **+25.8% YoY** (121,439 orders vs 96,527 in Jan 2024) without a proportional jump in retail foot traffic or retail revenue.
2. **Segmentation (`B2C Retail` vs `B2B Wholesale`):** Splitting orders by `is_b2b_order` in `fct_customer_orders` proves that **B2C Retail remained completely healthy**:
   * **B2C Retail (Jan 2025):** `96,439` orders (flat vs `96,527` in Jan 2024), **Retail AOV = \$109.74** (matching its 24-month baseline of **\$110.12**).
   * **B2B Wholesale (Jan 2025):** `25,000` orders (`20.59%` of Jan 2025 orders), **B2B AOV = \$75.72** (**-31.0%** below Retail AOV).
3. **Cross-Source Evidence (BigQuery $\leftrightarrow$ Cloud SQL $\leftrightarrow$ GCS):**
   * **Cloud SQL (`cymbal_pets_ops.public.customers`):** Exactly **100 new `Business` accounts** (`customer_id` `100,001`–`100,100`) signed up between `2025-01-01` and `2025-01-28`, completely disjoint from the **92,000 `Individual` (B2C) accounts** (`customer_id` `1`–`92,000`).
   * **BigQuery (`cymbal_pets.orders`):** All **25,000 `B2B-Wholesale` orders** (`2025-01-01`–`2025-01-31`) map 100% to `customer_id` `100,001`–`100,100` (averaging **250 orders per B2B account in 31 days**).
   * **GCS (`gs://silver-spark-516108-i6-cymbal-pets-raw/promo_events.json`):** The active January 2025 B2B campaign **`PROMO-B2BWHOLESALE`** (code **`BIGORDER25`**, 25% discount, `min_order_quantity: 2`, **no minimum dollar floor**) was redeemed on **22,919 of 25,000 B2B orders (91.68%)**. *(Data fidelity note: no `BIZWELCOME` code exists in `silver-spark-516108-i6`; the actual B2B launch promo code in BigQuery and GCS is `BIGORDER25`.)*
4. **Root Cause:** The **Marketing Ops B2B launch voucher (`BIGORDER25`)** lacked a minimum order dollar threshold (`min_order_quantity: 2` only), incentivizing the 100 newly onboarded `Business` accounts to split purchases into 25,000 small discounted orders (**91.96%** below \$150; B2B AOV **\$75.72**). Because BI blended B2B and B2C orders into a single AOV metric, this dragged blended AOV down by **-\$7.00/order** in January 2025—and as soon as `BIGORDER25` expired on `2025-01-31`, blended AOV immediately rebounded to **\$110.72** in February 2025.

---

## 2. Reconciliation with `fct_customer_orders` Mart (100% Exact Parity)

| Segment | Orders | Order Share | Net Revenue (\$) | Revenue Share | AOV (\$) | Promo Orders | Promo Rate | Customers | `customer_id` Range |
| :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | :---: |
| **B2C Retail** | 1,945,000 | 98.73% | 214,186,852.77 | 99.12% | 110.12 | 0 | 0.00% | 92,000 | `1` – `92,000` |
| **B2B Wholesale** | 25,000 | 1.27% | 1,892,967.36 | 0.88% | 75.72 | 22,919 | 91.68% | 100 | `100,001` – `100,100` |
| **Total (`fct_customer_orders`)** | **1,970,000** | **100.00%** | **216,079,820.13** | **100.00%** | **109.69** | **22,919** | **1.16%** | **92,100** | `1` – `100,100` |

---

## 3. Monthly Trend Around the Anomaly (`2024-10` – `2025-02`)

| Month | Total Orders | B2C Orders | B2B Orders | Net Revenue (\$) | Blended AOV (\$) | Retail AOV (\$) | B2B AOV (\$) | Promo Rate |
| :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 2024-10 | 68,883 | 68,883 | 0 | 7,610,053.97 | 110.48 | 110.48 | — | 0.00% |
| 2024-11 | 73,638 | 73,638 | 0 | 8,104,123.01 | 110.05 | 110.05 | — | 0.00% |
| 2024-12 | 110,274 | 110,274 | 0 | 12,140,942.48 | 110.10 | 110.10 | — | 0.00% |
| **2025-01** | **121,439** | **96,439** | **25,000** | **12,476,072.76** | **102.74** | **109.74** | **75.72** | **18.87%** |
| 2025-02 *(thru Feb 16)* | 35,368 | 35,368 | 0 | 3,916,047.57 | 110.72 | 110.72 | — | 0.00% |

*See [sales_diagnostic.ipynb](file:///e:/KTPM/Devfest%202026/reports/sales_diagnostic.ipynb) for the full interactive notebook with embedded `matplotlib` diagnostic charts.*
