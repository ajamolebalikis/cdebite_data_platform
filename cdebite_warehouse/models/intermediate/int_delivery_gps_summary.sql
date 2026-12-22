{{ config(materialized='view') }}

with ping_records as (

    select
        cast(ping_id as varchar) as ping_id,
        cast(courier_id as varchar) as courier_id,
        cast(order_id as varchar) as order_id,
        try_cast(ping_timestamp as timestamp) as ping_timestamp,
        try_cast(received_at as timestamp) as received_at,
        try_cast(latitude as double precision) as latitude,
        try_cast(longitude as double precision) as longitude,
        try_cast(speed_kmh as double precision) as speed_kmh,
        try_cast(accuracy_m as double precision) as accuracy_m,
        lower(trim(courier_status)) as courier_status
    from {{ ref('stg_driver_gps_pings') }}

),

unique_pings as (

    select
        ping_id,
        min(courier_id) as courier_id,
        min(order_id) as order_id,
        min(ping_timestamp) as ping_timestamp,
        min(received_at) as first_received_at,
        count(*) as received_record_count,
        min(speed_kmh) as speed_kmh,
        min(accuracy_m) as accuracy_m,
        min(courier_status) as courier_status
    from ping_records
    group by ping_id

)

select
    order_id,
    count(*) as gps_ping_count,
    count(distinct courier_id) as gps_courier_count,
    sum(received_record_count - 1) as repeated_receive_count,
    sum(case when courier_status = 'delivering' then 1 else 0 end)
        as delivering_ping_count,
    sum(case when courier_status = 'delivered' then 1 else 0 end)
        as delivered_ping_count,
    min(ping_timestamp) as first_ping_at,
    max(ping_timestamp) as last_ping_at,
    min(case when courier_status = 'delivered' then ping_timestamp end)
        as first_delivered_ping_at,
    cast(
        avg(
            {{ dbt.datediff("ping_timestamp", "first_received_at", 'second') }}
        )
        as decimal(18, 2)
    ) as avg_first_receive_lag_seconds,
    cast(
        avg(case when courier_status = 'delivering' then speed_kmh end)
        as decimal(18, 2)
    ) as avg_delivering_speed_kmh,
    cast(avg(accuracy_m) as decimal(18, 2)) as avg_gps_accuracy_m
from unique_pings
where order_id is not null
group by order_id