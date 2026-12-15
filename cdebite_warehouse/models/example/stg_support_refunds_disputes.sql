{{ config(materialized='view') }}

select
    nullif(trim(cast(ticket_id as varchar)), '') as ticket_id,
    nullif(trim(cast(order_id as varchar)), '') as order_id,
    nullif(trim(reason), '') as reason,

    nullif(trim(refund_amount), '') as refund_amount_raw,
    try_cast(
        nullif(trim(refund_amount), '') as decimal(18, 2)
    ) as refund_amount,

    nullif(lower(trim(status)), '') as status,

    nullif(trim(created_at), '') as created_at_raw,
    try_cast(nullif(trim(created_at), '') as timestamp) as created_at,

    cast(_source_row_number as integer) as source_row_number,
    _source_worksheet,
    _extracted_at_utc as source_extracted_at_utc
from {{ source('google_sheets_raw', 'support_refunds_disputes') }}