{{ config(materialized='view') }}

with orders as (

    select
        cast(order_id as varchar) as order_id,
        cast(restaurant_id as varchar) as restaurant_id,
        try_cast(placed_at as timestamp) as placed_at,
        subtotal_amount
    from {{ ref('stg_orders') }}

),

contracts as (

    select
        cast(restaurant_id as varchar) as restaurant_id,
        try_cast(commission_pct as decimal(18, 6)) as commission_pct,
        try_cast(effective_from as timestamp) as effective_from,
        try_cast(effective_to as timestamp) as effective_to
    from {{ ref('stg_restaurant_commission_contracts') }}

)

select
    o.order_id,
    c.commission_pct,
    cast(o.subtotal_amount * c.commission_pct / 100 as decimal(18, 2))
        as restaurant_commission_amount,
    c.effective_from as contract_effective_from,
    c.effective_to as contract_effective_to
from orders o
left join contracts c
    on o.restaurant_id = c.restaurant_id
   and cast(o.placed_at as date) >= c.effective_from
and (
    cast(o.placed_at as date) <= c.effective_to
    or c.effective_to is null
)