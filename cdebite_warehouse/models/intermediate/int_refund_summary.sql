{{ config(materialized='view') }}

select
    cast(order_id as varchar) as order_id,
    count(*) as refund_ticket_count,
    sum(
        case when lower(trim(status)) = 'approved' then 1 else 0 end
    ) as approved_refund_count,
    sum(
        case when lower(trim(status)) = 'pending' then 1 else 0 end
    ) as pending_refund_count,
    sum(
        case when lower(trim(status)) = 'rejected' then 1 else 0 end
    ) as rejected_refund_count,
    cast(
        sum(
            case
                when lower(trim(status)) = 'approved' then refund_amount
                else 0
            end
        )
        as decimal(18, 2)
    ) as approved_refund_amount
from {{ ref('stg_support_refunds_disputes') }}
group by order_id