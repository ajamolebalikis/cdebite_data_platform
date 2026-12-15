{{ config(materialized='view') }}

select
    nullif(trim(cast(contract_id as varchar)), '') as contract_id,
    nullif(trim(cast(restaurant_id as varchar)), '') as restaurant_id,
    nullif(trim(restaurant_name), '') as restaurant_name,

    nullif(trim(commission_pct), '') as commission_pct_raw,
    try_cast(
        nullif(trim(commission_pct), '') as decimal(9, 4)
    ) as commission_pct,

    nullif(trim(onboarding_fee), '') as onboarding_fee_raw,
    try_cast(
        nullif(trim(onboarding_fee), '') as decimal(18, 2)
    ) as onboarding_fee,

    nullif(trim(effective_from), '') as effective_from_raw,
    try_cast(nullif(trim(effective_from), '') as date) as effective_from,

    nullif(trim(effective_to), '') as effective_to_raw,
    try_cast(nullif(trim(effective_to), '') as date) as effective_to,

    cast(_source_row_number as integer) as source_row_number,
    _source_worksheet,
    _extracted_at_utc as source_extracted_at_utc
from {{ source('google_sheets_raw', 'restaurant_commission_contracts') }}