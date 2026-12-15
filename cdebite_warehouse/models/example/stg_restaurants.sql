{{ config(materialized='view') }}

select
    cast(restaurant_id as varchar) as restaurant_id,
    nullif(trim(restaurant_name), '') as restaurant_name,
    nullif(lower(trim(cuisine_type)), '') as cuisine_type,
    nullif(lower(trim(city)), '') as city,
    nullif(trim(street_address), '') as street_address,
    latitude,
    longitude,
    cast(avg_prep_time_mins as integer) as avg_prep_time_mins,
    cast(is_active as boolean) as is_active,
    created_at,
    updated_at,
    _extracted_at_utc as source_extracted_at_utc
from {{ source('postgres_raw', 'restaurants') }}