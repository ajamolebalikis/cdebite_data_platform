{{ config(materialized='view') }}

with orders as (

    select
        cast(o.order_id as varchar) as order_id,
        cast(o.courier_id as varchar) as courier_id,
        lower(trim(r.city)) as city,
        try_cast(o.picked_up_at as timestamp) as picked_up_at
    from {{ ref('stg_orders') }} o
    left join {{ ref('stg_restaurants') }} r
        on cast(o.restaurant_id as varchar)
         = cast(r.restaurant_id as varchar)

),

shifts as (

    select
        cast(shift_id as varchar) as shift_id,
        cast(courier_id as varchar) as courier_id,
        lower(trim(city)) as city,
        lower(trim(vehicle_type)) as vehicle_type,
        try_cast(shift_start_ts as timestamp) as shift_start_at,
        try_cast(shift_end_ts as timestamp) as shift_end_at,
        try_cast(base_hourly_rate as decimal(18, 2)) as base_hourly_rate,
        try_cast(peak_bonus_per_order as decimal(18, 2)) as peak_bonus_per_order
    from {{ ref('stg_courier_shifts_incentives') }}

),

matches as (

    select
        o.order_id,
        s.shift_id,
        s.vehicle_type,
        s.shift_start_at,
        s.shift_end_at,
        s.base_hourly_rate,
        s.peak_bonus_per_order
    from orders o
    left join shifts s
        on o.courier_id = s.courier_id
       and o.city = s.city
       and o.picked_up_at between s.shift_start_at and s.shift_end_at

)

select
    order_id,
    count(shift_id) as matching_shift_count,
    case when count(shift_id) = 1 then max(shift_id) end as matched_shift_id,
    case when count(shift_id) = 1 then max(vehicle_type) end as vehicle_type,
    case when count(shift_id) = 1 then max(shift_start_at) end as shift_start_at,
    case when count(shift_id) = 1 then max(shift_end_at) end as shift_end_at,
    case when count(shift_id) = 1 then max(base_hourly_rate) end as base_hourly_rate,
    case when count(shift_id) = 1 then max(peak_bonus_per_order) end as peak_bonus_per_order
from matches
group by order_id