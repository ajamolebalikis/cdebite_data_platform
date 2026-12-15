{{ config(materialized='view') }}

select
    cast(courier_id as varchar) as courier_id,
    lower(trim(city)) as city,
    count(*) as shift_count,
    sum(
        date_diff(
            'minute',
            try_cast(shift_start_ts as timestamp),
            try_cast(shift_end_ts as timestamp)
        )
    ) as scheduled_minutes
from {{ ref('stg_courier_shifts_incentives') }}
where try_cast(shift_start_ts as timestamp) is not null
  and try_cast(shift_end_ts as timestamp) is not null
  and try_cast(shift_end_ts as timestamp) >= try_cast(shift_start_ts as timestamp)
group by
    cast(courier_id as varchar),
    lower(trim(city))