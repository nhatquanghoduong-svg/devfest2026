-- Task 04: 30-Day Forward Daily AOV Forecast via Native BigQuery AI.FORECAST (TimesFM 2.5)
-- Compares two operational scenarios with 95% confidence intervals (lower & upper bounds):
--   1. baseline_current_vouchers : Maintaining current voucher rules across all orders
--   2. policy_b2b_min_150        : Imposing a $150 minimum order threshold on B2B accounts

WITH order_items_agg AS (
  SELECT
    order_id,
    ROUND(SUM(price), 2) AS order_total
  FROM `silver-spark-516108-i6.cymbal_pets.order_items`
  WHERE order_item_id IS NOT NULL
    AND order_id IS NOT NULL
    AND quantity > 0
    AND price >= 0
  GROUP BY order_id
),

fct_customer_orders AS (
  SELECT
    o.order_id,
    o.order_date,
    UPPER(TRIM(o.order_type)) = 'B2B-WHOLESALE' AS is_b2b_order,
    COALESCE(oi.order_total, 0.0) AS order_total
  FROM `silver-spark-516108-i6.cymbal_pets.orders` AS o
  LEFT JOIN order_items_agg AS oi
    ON o.order_id = oi.order_id
  WHERE o.order_date BETWEEN DATE '2023-01-01' AND DATE '2025-12-31'
    AND o.order_id IS NOT NULL
),

daily_aov_scenarios AS (
  SELECT
    'baseline_current_vouchers' AS scenario,
    order_date,
    ROUND(AVG(order_total), 2) AS daily_aov
  FROM fct_customer_orders
  GROUP BY order_date

  UNION ALL

  SELECT
    'policy_b2b_min_150' AS scenario,
    order_date,
    ROUND(AVG(order_total), 2) AS daily_aov
  FROM fct_customer_orders
  WHERE NOT is_b2b_order
     OR order_total >= 150.0
  GROUP BY order_date
)

SELECT
  scenario,
  DATE(forecast_timestamp) AS forecast_date,
  ROUND(forecast_value, 2) AS forecast_aov,
  ROUND(prediction_interval_lower_bound, 2) AS lower_bound_95,
  ROUND(prediction_interval_upper_bound, 2) AS upper_bound_95,
  confidence_level,
  ai_forecast_status
FROM AI.FORECAST(
  TABLE daily_aov_scenarios,
  data_col => 'daily_aov',
  timestamp_col => 'order_date',
  id_cols => ['scenario'],
  horizon => 30,
  confidence_level => 0.95,
  model => 'TimesFM 2.5'
)
ORDER BY scenario, forecast_date;
