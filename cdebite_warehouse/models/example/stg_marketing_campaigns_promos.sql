{{ config(materialized='view') }}

select
    nullif(trim(cast(campaign_promo_id as varchar)), '') as campaign_promo_id,
    nullif(trim(campaign_name), '') as campaign_name,
    nullif(upper(trim(promo_code)), '') as promo_code,
    nullif(lower(trim(discount_type)), '') as discount_type,

    nullif(trim(discount_value), '') as discount_value_raw,
    try_cast(
        nullif(trim(discount_value), '') as decimal(18, 2)
    ) as discount_value,

    nullif(trim(min_order_subtotal), '') as min_order_subtotal_raw,
    try_cast(
        nullif(trim(min_order_subtotal), '') as decimal(18, 2)
    ) as min_order_subtotal,

    nullif(trim(start_date), '') as start_date_raw,
    try_cast(nullif(trim(start_date), '') as date) as start_date,

    nullif(trim(end_date), '') as end_date_raw,
    try_cast(nullif(trim(end_date), '') as date) as end_date,

    nullif(lower(trim(target_city)), '') as target_city,
    cast(_source_row_number as integer) as source_row_number,
    _source_worksheet,
    _extracted_at_utc as source_extracted_at_utc
from {{ source('google_sheets_raw', 'marketing_campaigns_promos') }}