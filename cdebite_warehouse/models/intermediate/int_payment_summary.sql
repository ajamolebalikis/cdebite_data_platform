{{ config(materialized='view') }}

select
    cast(order_id as varchar) as order_id,
    count(*) as payment_attempt_count,
    sum(case when lower(trim(payment_status)) = 'succeeded' then 1 else 0 end)
        as successful_attempt_count,
    sum(case when lower(trim(payment_status)) = 'failed' then 1 else 0 end)
        as failed_attempt_count,
    cast(
        sum(
            case
                when lower(trim(payment_status)) = 'succeeded' then amount
                else 0
            end
        )
        as decimal(18, 2)
    ) as successful_payment_amount
from {{ ref('stg_payments') }}
group by order_id