{{ config(materialized='view') }}

select
    nullif(trim(cast(shift_id as varchar)), '') as shift_id,
    nullif(trim(cast(courier_id as varchar)), '') as courier_id,
    nullif(lower(trim(city)), '') as city,
    nullif(lower(trim(vehicle_type)), '') as vehicle_type,

    nullif(trim(shift_start_ts), '') as shift_start_ts_raw,
    try_cast(nullif(trim(shift_start_ts), '') as timestamp) as shift_start_ts,

    nullif(trim(shift_end_ts), '') as shift_end_ts_raw,
    try_cast(nullif(trim(shift_end_ts), '') as timestamp) as shift_end_ts,

    nullif(trim(base_hourly_rate), '') as base_hourly_rate_raw,
    try_cast(
        nullif(trim(base_hourly_rate), '') as decimal(18, 2)
    ) as base_hourly_rate,

    nullif(trim(peak_bonus_per_order), '') as peak_bonus_per_order_raw,
    try_cast(
        nullif(trim(peak_bonus_per_order), '') as decimal(18, 2)
    ) as peak_bonus_per_order,

    cast(_source_row_number as integer) as source_row_number,
    _source_worksheet,
    _extracted_at_utc as source_extracted_at_utc
from {{ source('google_sheets_raw', 'courier_shifts_incentives') }}