{{
    config(
        materialized = "view"
    )
}}

-- Staging model for Cymbal Pets orders.
-- Applies column pruning, string normalization, defensive deduplication on order_id,
-- and standardizes the B2B wholesale classification flag (is_b2b_order).

with source_orders as (
    select
        order_id,
        customer_id,
        order_date,
        order_type,
        payment_method,
        shipping_address_city,
        store_id,
        promo_code
    from {{ source('cymbal_pets', 'orders') }}
    where order_id is not null
      and order_date is not null
),

cleaned_orders as (
    select
        cast(order_id as int64) as order_id,
        cast(customer_id as int64) as customer_id,
        cast(order_date as date) as order_date,
        trim(order_type) as order_type,
        trim(payment_method) as payment_method,
        nullif(trim(shipping_address_city), '') as shipping_address_city,
        cast(store_id as int64) as store_id,
        nullif(upper(trim(promo_code)), '') as promo_code,
        case
            when upper(trim(order_type)) = 'B2B-WHOLESALE' then true
            else false
        end as is_b2b_order,
        case
            when upper(trim(order_type)) = 'B2B-WHOLESALE' then 'B2B'
            else 'B2C'
        end as customer_segment
    from source_orders
    qualify row_number() over (
        partition by order_id
        order by order_date desc
    ) = 1
)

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
from cleaned_orders
