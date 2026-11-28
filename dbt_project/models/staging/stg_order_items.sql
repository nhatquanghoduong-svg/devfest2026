{{
    config(
        materialized = "view"
    )
}}

-- Staging model for Cymbal Pets order line items.
-- Applies column pruning, invalid-record filtering, and defensive deduplication on order_item_id.

with source_order_items as (
    select
        order_item_id,
        order_id,
        product_id,
        quantity,
        price
    from {{ source('cymbal_pets', 'order_items') }}
    where order_item_id is not null
      and order_id is not null
      and quantity > 0
      and price >= 0
),

cleaned_order_items as (
    select
        cast(order_item_id as int64) as order_item_id,
        cast(order_id as int64) as order_id,
        cast(product_id as int64) as product_id,
        cast(quantity as int64) as quantity,
        cast(price as float64) as line_total_price
    from source_order_items
    qualify row_number() over (
        partition by order_item_id
        order by order_id desc
    ) = 1
)

select
    order_item_id,
    order_id,
    product_id,
    quantity,
    line_total_price
from cleaned_order_items
