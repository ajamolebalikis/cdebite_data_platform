{{ config(materialized='table') }}

with orders as (

    select *
    from {{ ref('stg_orders') }}

),

items as (

    select *
    from {{ ref('int_order_item_totals') }}

),

payments as (

    select *
    from {{ ref('int_payment_summary') }}

),

refunds as (

    select *
    from {{ ref('int_refund_summary') }}

),

commissions as (

    select *
    from {{ ref('int_order_commission') }}

)

select
    cast(o.order_id as varchar) as order_id,
    cast(o.user_id as varchar) as user_id,
    cast(o.restaurant_id as varchar) as restaurant_id,
    cast(o.courier_id as varchar) as courier_id,
    upper(nullif(trim(cast(o.promo_code as varchar)), '')) as promo_code,
    lower(trim(o.order_status)) as order_status,
    try_cast(o.subtotal_amount as decimal(18, 2)) as subtotal_amount,
    try_cast(o.delivery_fee as decimal(18, 2)) as delivery_fee,
    try_cast(o.discount_amount as decimal(18, 2)) as discount_amount,
    try_cast(o.total_amount as decimal(18, 2)) as total_amount,
    try_cast(o.placed_at as timestamp) as placed_at,
    try_cast(o.preparing_at as timestamp) as preparing_at,
    try_cast(o.picked_up_at as timestamp) as picked_up_at,
    try_cast(o.delivered_at as timestamp) as delivered_at,
    try_cast(o.cancelled_at as timestamp) as cancelled_at,

    coalesce(i.item_line_count, 0) as item_line_count,
    coalesce(i.item_quantity, 0) as item_quantity,
    i.item_subtotal_from_lines,
    i.item_subtotal_calculated,
    i.item_subtotal_variance,

    coalesce(p.payment_attempt_count, 0) as payment_attempt_count,
    coalesce(p.successful_attempt_count, 0) as successful_attempt_count,
    coalesce(p.failed_attempt_count, 0) as failed_attempt_count,
    coalesce(p.successful_payment_amount, 0) as successful_payment_amount,

    coalesce(r.refund_ticket_count, 0) as refund_ticket_count,
    coalesce(r.approved_refund_count, 0) as approved_refund_count,
    coalesce(r.pending_refund_count, 0) as pending_refund_count,
    coalesce(r.rejected_refund_count, 0) as rejected_refund_count,
    coalesce(r.approved_refund_amount, 0) as approved_refund_amount,

    c.commission_pct,
    c.restaurant_commission_amount,
    c.contract_effective_from,
    c.contract_effective_to

from orders o
left join items i
    on cast(o.order_id as varchar) = i.order_id
left join payments p
    on cast(o.order_id as varchar) = p.order_id
left join refunds r
    on cast(o.order_id as varchar) = r.order_id
left join commissions c
    on cast(o.order_id as varchar) = c.order_id