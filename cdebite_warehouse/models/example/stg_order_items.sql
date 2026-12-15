{{ config(materialized='view') }}

select
    cast(order_item_id as varchar) as order_item_id,
    cast(order_id as varchar) as order_id,
    nullif(trim(item_name), '') as item_name,
    nullif(lower(trim(item_category)), '') as item_category,
    cast(quantity as integer) as quantity,
    cast(unit_price as decimal(18, 2)) as unit_price,
    cast(line_total as decimal(18, 2)) as line_total,
    created_at,
    _extracted_at_utc as source_extracted_at_utc
from {{ source('postgres_raw', 'order_items') }}