{{ config(materialized='view') }}

select
    cast(order_id as varchar) as order_id,
    count(*) as item_line_count,
    sum(quantity) as item_quantity,
    cast(sum(line_total) as decimal(18, 2)) as item_subtotal_from_lines,
    cast(
        sum(unit_price * quantity) as decimal(18, 2)
    ) as item_subtotal_calculated,
    cast(
        sum(line_total) - sum(unit_price * quantity)
        as decimal(18, 2)
    ) as item_subtotal_variance
from {{ ref('stg_order_items') }}
group by order_id