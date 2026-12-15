{{ config(materialized='view') }}

select
    cast(payment_id as varchar) as payment_id,
    cast(order_id as varchar) as order_id,
    nullif(lower(trim(payment_method)), '') as payment_method,
    nullif(lower(trim(payment_status)), '') as payment_status,
    cast(amount as decimal(18, 2)) as amount,
    upper(trim(currency)) as currency,
    nullif(trim(provider_txn_ref), '') as provider_txn_ref,
    cast(attempt_number as integer) as attempt_number,
    created_at,
    updated_at,
    _extracted_at_utc as source_extracted_at_utc
from {{ source('postgres_raw', 'payments') }}