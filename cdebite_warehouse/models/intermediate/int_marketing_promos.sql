{{ config(materialized='view') }}

select
    cast(campaign_promo_id as varchar) as campaign_promo_id,
    nullif(upper(trim(cast(promo_code as varchar))), '') as promo_code,
    nullif(trim(campaign_name), '') as campaign_name,
    lower(trim(discount_type)) as discount_type,
    try_cast(discount_value as decimal(18, 2)) as discount_value,
    try_cast(min_order_subtotal as decimal(18, 2)) as min_order_subtotal,
    try_cast(start_date as date) as start_date,
    try_cast(end_date as date) as end_date,
    nullif(trim(target_city), '') as target_city
from {{ ref('stg_marketing_campaigns_promos') }}