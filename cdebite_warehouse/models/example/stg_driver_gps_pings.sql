{{ config(materialized='view') }}

select
    cast(ping_id as varchar) as ping_id,
    cast(courier_id as varchar) as courier_id,
    cast(order_id as varchar) as order_id,
    ping_timestamp,
    received_at,
    cast(latitude as double precision) as latitude,
    cast(longitude as double precision) as longitude,
    cast(speed_kmh as double precision) as speed_kmh,
    cast(heading_deg as double precision) as heading_deg,
    cast(accuracy_m as double precision) as accuracy_m,
    nullif(lower(trim(courier_status)), '') as courier_status,
    cast(battery_pct as integer) as battery_pct,
    cast(year as integer) as ping_year,
    cast(month as integer) as ping_month,
    cast(day as integer) as ping_day
from {{ source('s3_raw', 'driver_gps_pings') }}