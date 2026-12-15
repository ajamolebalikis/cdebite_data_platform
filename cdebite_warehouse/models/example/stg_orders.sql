{{ config(materialized='view') }}

select
    cast(order_id as varchar) as order_id,
    cast(user_id as varchar) as user_id,
    cast(restaurant_id as varchar) as restaurant_id,
    cast(courier_id as varchar) as courier_id,
    nullif(upper(trim(promo_code)), '') as promo_code,
    nullif(lower(trim(order_status)), '') as order_status,
    cast(subtotal_amount as decimal(18, 2)) as subtotal_amount,
    cast(delivery_fee as decimal(18, 2)) as delivery_fee,
    cast(discount_amount as decimal(18, 2)) as discount_amount,
    cast(total_amount as decimal(18, 2)) as total_amount,
    placed_at,
    preparing_at,
    picked_up_at,
    delivered_at,
    cancelled_at,
    updated_at,
    _extracted_at_utc as source_extracted_at_utc
from {{ source('postgres_raw', 'orders') }}