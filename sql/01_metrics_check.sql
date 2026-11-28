-- Task 01: Cross-Source KPI & Reconciliation Query (BigQuery GoogleSQL)
-- Optimizations applied:
--   1. Strict column pruning (no wildcard projections)
--   2. Early predicate pushdown on order_date and non-null/valid keys
--   3. Early aggregation on order_items prior to joining orders
--   4. Pre-join deduplication on promo_events via QUALIFY ROW_NUMBER() = 1

WITH order_items_agg AS (
  SELECT
    order_id,
    COUNT(order_item_id) AS item_line_count,
    SUM(quantity) AS total_units,
    ROUND(SUM(price), 2) AS order_total
  FROM `silver-spark-516108-i6.cymbal_pets.order_items`
  WHERE order_item_id IS NOT NULL
    AND order_id IS NOT NULL
    AND quantity > 0
    AND price >= 0
  GROUP BY order_id
),

orders_filtered AS (
  SELECT
    order_id,
    customer_id,
    order_date,
    TRIM(order_type) AS order_type,
    UPPER(TRIM(order_type)) = 'B2B-WHOLESALE' AS is_b2b_order,
    NULLIF(UPPER(TRIM(promo_code)), '') AS promo_code
  FROM `silver-spark-516108-i6.cymbal_pets.orders`
  WHERE order_date BETWEEN DATE '2023-01-01' AND DATE '2025-12-31'
    AND order_id IS NOT NULL
),

promo_events_deduped AS (
  SELECT
    promo_id,
    UPPER(TRIM(promo_code)) AS promo_code,
    campaign_name,
    discount_value,
    start_date,
    end_date,
    promo_status
  FROM (
    SELECT 'PROMO-SUMMER' AS promo_id, 'PETSUMMER15' AS promo_code, 'Summer Pet Care Sale' AS campaign_name, 15.0 AS discount_value, DATE '2024-06-01' AS start_date, DATE '2024-06-30' AS end_date, 'completed' AS promo_status
    UNION ALL
    SELECT 'PROMO-B2BWHOLESALE', 'BIGORDER25', 'B2B Wholesale Push', 25.0, DATE '2025-01-01', DATE '2025-01-31', 'active'
    UNION ALL
    SELECT 'PROMO-LOYALTY', 'LOYAL10', 'Loyalty Member Holiday Bonus', 10.0, DATE '2024-12-15', DATE '2024-12-31', 'completed'
  )
  QUALIFY ROW_NUMBER() OVER (
    PARTITION BY UPPER(TRIM(promo_code))
    ORDER BY
      CASE WHEN LOWER(promo_status) = 'active' THEN 0 ELSE 1 END ASC,
      end_date DESC,
      start_date DESC,
      promo_id DESC
  ) = 1
),

fct_orders AS (
  SELECT
    o.order_id,
    o.customer_id,
    o.order_date,
    o.order_type,
    o.is_b2b_order,
    o.promo_code,
    pe.promo_id,
    pe.campaign_name,
    COALESCE(oi.total_units, 0) AS total_units,
    COALESCE(oi.order_total, 0.0) AS order_total
  FROM orders_filtered AS o
  LEFT JOIN order_items_agg AS oi
    ON o.order_id = oi.order_id
  LEFT JOIN promo_events_deduped AS pe
    ON o.promo_code = pe.promo_code
   AND o.order_date BETWEEN pe.start_date AND pe.end_date
)

SELECT
  CASE WHEN is_b2b_order THEN 'B2B' ELSE 'B2C' END AS customer_segment,
  COUNT(*) AS total_orders,
  COUNT(DISTINCT order_id) AS distinct_orders,
  ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS order_share_pct,
  ROUND(SUM(order_total), 2) AS net_revenue,
  ROUND(100.0 * SUM(order_total) / SUM(SUM(order_total)) OVER (), 2) AS revenue_share_pct,
  ROUND(SAFE_DIVIDE(SUM(order_total), COUNT(DISTINCT order_id)), 2) AS aov,
  COUNTIF(promo_code IS NOT NULL) AS promo_orders,
  ROUND(100.0 * SAFE_DIVIDE(COUNTIF(promo_code IS NOT NULL), COUNT(*)), 2) AS promo_rate_pct,
  COUNT(DISTINCT customer_id) AS distinct_customers,
  MIN(customer_id) AS min_customer_id,
  MAX(customer_id) AS max_customer_id,
  MIN(order_date) AS first_order_date,
  MAX(order_date) AS last_order_date
FROM fct_orders
GROUP BY customer_segment
ORDER BY customer_segment;
