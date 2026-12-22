{{ config(materialized='table') }}

with orders as (

    select
        cast(order_id as varchar) as order_id,
        cast(courier_id as varchar) as courier_id,
        lower(trim(order_status)) as order_status,
        try_cast(placed_at as timestamp) as placed_at,
        try_cast(picked_up_at as timestamp) as picked_up_at,
        try_cast(delivered_at as timestamp) as delivered_at
    from {{ ref('stg_orders') }}

),

gps as (

    select *
    from {{ ref('int_delivery_gps_summary') }}

)

select
    o.order_id,
    o.courier_id,
    o.order_status,
    o.placed_at,
    o.picked_up_at,
    o.delivered_at,

    coalesce(g.gps_ping_count, 0) as gps_ping_count,
    coalesce(g.repeated_receive_count, 0) as repeated_receive_count,
    g.first_ping_at,
    g.last_ping_at,
    g.first_delivered_ping_at,
    g.avg_first_receive_lag_seconds,
    g.avg_delivering_speed_kmh,
    g.avg_gps_accuracy_m,

    cast(
        {{ dbt.datediff("o.picked_up_at", "o.delivered_at", 'second') }} / 60.0
        as decimal(18, 2)
    ) as pickup_to_order_delivery_minutes,

    cast(
        {{ dbt.datediff("g.first_ping_at", "g.first_delivered_ping_at", 'second') }} / 60.0
        as decimal(18, 2)
    ) as gps_observed_delivery_minutes,

    {{ dbt.datediff("g.first_delivered_ping_at", "o.delivered_at", 'second') }} as order_timestamp_minus_gps_delivered_seconds

from orders o
left join gps g
    on o.order_id = g.order_id