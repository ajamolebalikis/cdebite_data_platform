{{ config(materialized='view') }}

select
    cast(user_id as varchar) as user_id,
    nullif(trim(full_name), '') as full_name,
    nullif(lower(trim(email)), '') as email,
    nullif(trim(phone_number), '') as phone_number,
    nullif(lower(trim(city)), '') as city,
    signup_at,
    nullif(lower(trim(account_status)), '') as account_status,
    updated_at,
    _extracted_at_utc as source_extracted_at_utc
from {{ source('postgres_raw', 'users') }}