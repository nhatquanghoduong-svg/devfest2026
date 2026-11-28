{{
    config(
        materialized = "incremental",
        unique_key = "order_id",
        incremental_strategy = "merge",
        partition_by = {
            "field": "order_date",
            "data_type": "date",
            "granularity": "day"
        },
        cluster_by = ["is_b2b_order", "order_type", "customer_id"]
    )
}}

-- Customer orders fact table at strict 1-row-per-order_id grain.
-- BigQuery optimizations:
--   * Incremental merge strategy on order_id with order_date partition pruning
--   * Daily partitioning by order_date + clustering by is_b2b_order, order_type, customer_id
--   * Early aggregation on stg_order_items before joining to stg_orders
--   * Pre-join deduplication on promo_events via QUALIFY ROW_NUMBER() = 1 to prevent 1:N fan-out

with orders as (
    select
        order_id,
        customer_id,
        order_date,
        order_type,
        customer_segment,
        is_b2b_order,
        payment_method,
        shipping_address_city,
        store_id,
        promo_code
    from {{ ref('stg_orders') }}
    {% if is_incremental() %}
    where order_date >= (
        select coalesce(date_sub(max(order_date), interval 3 day), date '2023-01-01')
        from {{ this }}
    )
    {% endif %}
),

order_items_agg as (
    select
        oi.order_id,
        count(oi.order_item_id) as item_line_count,
        sum(oi.quantity) as total_units,
        round(sum(oi.line_total_price), 2) as order_total
    from {{ ref('stg_order_items') }} as oi
    where exists (
        select 1
        from orders as o
        where o.order_id = oi.order_id
    )
    group by oi.order_id
),

-- Source promo_events metadata from gs://silver-spark-516108-i6-cymbal-pets-raw/promo_events.json.
promo_events_raw as (
    select
        'PROMO-SUMMER' as promo_id,
        'PETSUMMER15' as promo_code,
        'Summer Pet Care Sale' as campaign_name,
        'percentage' as discount_type,
        15.0 as discount_value,
        date '2024-06-01' as start_date,
        date '2024-06-30' as end_date,
        'All' as target_segment,
        1 as min_order_quantity,
        'Online' as channel,
        'completed' as promo_status
    union all
    select
        'PROMO-B2BWHOLESALE',
        'BIGORDER25',
        'B2B Wholesale Push',
        'percentage',
        25.0,
        date '2025-01-01',
        date '2025-01-31',
        'B2B',
        2,
        'B2B-Wholesale',
        'active'
    union all
    select
        'PROMO-LOYALTY',
        'LOYAL10',
        'Loyalty Member Holiday Bonus',
        'percentage',
        10.0,
        date '2024-12-15',
        date '2024-12-31',
        'Loyalty Members',
        1,
        'Online',
        'completed'
),

-- Deduplicate promo_events to 1 row per normalized promo_code prior to joining
-- so overlapping or repeated campaign rows cannot cause a 1:N fan-out on order_id.
promo_events_deduped as (
    select
        trim(promo_id) as promo_id,
        upper(trim(promo_code)) as promo_code,
        trim(campaign_name) as promo_campaign_name,
        trim(discount_type) as promo_discount_type,
        cast(discount_value as float64) as promo_discount_value,
        start_date as promo_start_date,
        end_date as promo_end_date,
        trim(target_segment) as promo_target_segment,
        cast(min_order_quantity as int64) as promo_min_order_quantity,
        trim(channel) as promo_channel,
        trim(promo_status) as promo_status
    from promo_events_raw
    where promo_code is not null
      and trim(promo_code) != ''
    qualify row_number() over (
        partition by upper(trim(promo_code))
        order by
            case when lower(trim(promo_status)) = 'active' then 0 else 1 end asc,
            end_date desc,
            start_date desc,
            promo_id desc
    ) = 1
)

select
    o.order_id,
    o.customer_id,
    o.order_date,
    o.order_type,
    o.customer_segment,
    o.is_b2b_order,
    o.payment_method,
    o.shipping_address_city,
    o.store_id,
    o.promo_code,
    pe.promo_id,
    pe.promo_campaign_name,
    pe.promo_discount_type,
    pe.promo_discount_value,
    pe.promo_start_date,
    pe.promo_end_date,
    pe.promo_target_segment,
    pe.promo_status,
    coalesce(oi.item_line_count, 0) as item_line_count,
    coalesce(oi.total_units, 0) as total_units,
    coalesce(oi.order_total, 0.0) as order_total
from orders as o
left join order_items_agg as oi
    on o.order_id = oi.order_id
left join promo_events_deduped as pe
    on o.promo_code = pe.promo_code
   and o.order_date between pe.promo_start_date and pe.promo_end_date
