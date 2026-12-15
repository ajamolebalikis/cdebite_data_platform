{{ config(materialized='view') }}

with orders as (

    select
        cast(o.order_id as varchar) as order_id,
        upper(nullif(trim(cast(o.promo_code as varchar)), '')) as promo_code,
        lower(trim(r.city)) as order_city,
        cast(o.placed_at as date) as order_date,
        try_cast(o.subtotal_amount as decimal(18, 2)) as subtotal_amount,
        try_cast(o.discount_amount as decimal(18, 2)) as order_discount_amount
    from {{ ref('fct_orders') }} o
    left join {{ ref('stg_restaurants') }} r
        on o.restaurant_id = cast(r.restaurant_id as varchar)

),

promos as (

    select
        cast(campaign_promo_id as varchar) as campaign_promo_id,
        upper(nullif(trim(promo_code), '')) as promo_code,
        campaign_name,
        discount_type,
        discount_value,
        min_order_subtotal,
        start_date,
        end_date,
        lower(nullif(trim(target_city), '')) as target_city
    from {{ ref('int_marketing_promos') }}

),

matches as (

    select
        o.order_id,
        o.promo_code as order_promo_code,
        o.order_city,
        o.order_date,
        o.subtotal_amount,
        o.order_discount_amount,
        p.campaign_promo_id,
        p.campaign_name,
        p.discount_type,
        p.discount_value,
        p.min_order_subtotal,
        p.start_date as campaign_start_date,
        p.end_date as campaign_end_date,
        p.target_city
    from orders o
    left join promos p
        on o.promo_code = p.promo_code
       and o.order_date between p.start_date and p.end_date

)

select
    order_id,
    order_promo_code,
    count(campaign_promo_id) as campaign_match_count,

    case
        when count(campaign_promo_id) = 0 and order_promo_code is null
            then 'no_promo_code'
        when count(campaign_promo_id) = 0
            then 'no_campaign_match'
        when count(campaign_promo_id) > 1
            then 'multiple_campaign_matches'
        when max(target_city) = 'all'
            then 'global_campaign'
        when max(target_city) = max(order_city)
            then 'target_city_match'
        else 'outside_target_city'
    end as promo_attribution_status,

    case when count(campaign_promo_id) = 1
        then max(campaign_promo_id)
    end as campaign_promo_id,
    case when count(campaign_promo_id) = 1
        then max(campaign_name)
    end as campaign_name,
    case when count(campaign_promo_id) = 1
        then max(discount_type)
    end as discount_type,
    case when count(campaign_promo_id) = 1
        then max(discount_value)
    end as campaign_discount_value,
    case when count(campaign_promo_id) = 1
        then max(min_order_subtotal)
    end as min_order_subtotal,
    case when count(campaign_promo_id) = 1
        then max(campaign_start_date)
    end as campaign_start_date,
    case when count(campaign_promo_id) = 1
        then max(campaign_end_date)
    end as campaign_end_date,
    case when count(campaign_promo_id) = 1
        then max(target_city)
    end as target_city,
    max(order_city) as order_city,
    max(order_date) as order_date,
    max(subtotal_amount) as subtotal_amount,
    max(order_discount_amount) as order_discount_amount

from matches
group by order_id, order_promo_code