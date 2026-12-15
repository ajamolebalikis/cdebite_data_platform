{{ config(materialized='view') }}

select
    cast(event_id as varchar) as event_id,
    cast(session_id as varchar) as session_id,
    cast(user_id as varchar) as user_id,
    cast(order_id as varchar) as order_id,
    cast(restaurant_id as varchar) as restaurant_id,
    nullif(lower(trim(event_name)), '') as event_name,
    event_timestamp,
    ingested_at,
    nullif(upper(trim(promo_code)), '') as promo_code,
    nullif(lower(trim(device_platform)), '') as device_platform,
    nullif(trim(app_version), '') as app_version,
    nullif(lower(trim(city)), '') as city,
    event_properties,
    cast(year as integer) as event_year,
    cast(month as integer) as event_month,
    cast(day as integer) as event_day
from {{ source('s3_raw', 'app_events') }}