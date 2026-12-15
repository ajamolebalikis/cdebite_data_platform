{{ config(materialized='view') }}

select
    cast(courier_id as varchar) as courier_id,
    nullif(trim(full_name), '') as full_name,
    nullif(trim(phone_number), '') as phone_number,
    nullif(lower(trim(city)), '') as city,
    nullif(lower(trim(vehicle_type)), '') as vehicle_type,
    created_at,
    _extracted_at_utc as source_extracted_at_utc
from {{ source('postgres_raw', 'couriers') }}