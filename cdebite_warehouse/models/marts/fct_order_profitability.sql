{{ config(materialized='table') }}

with orders as (

    select *
    from {{ ref('fct_orders') }}

),

delivery as (

    select
        order_id,
        pickup_to_order_delivery_minutes
    from {{ ref('fct_delivery_performance') }}

),

shift_match as (

    select
        order_id,
        matching_shift_count,
        matched_shift_id,
        base_hourly_rate,
        peak_bonus_per_order
    from {{ ref('int_order_courier_shift_match') }}

),

promos as (

    select
        order_id,
        campaign_match_count,
        promo_attribution_status,
        campaign_promo_id,
        campaign_name,
        discount_type,
        campaign_discount_value,
        target_city
    from {{ ref('int_order_promo_attribution') }}

),

components as (

    select
        o.order_id,
        o.user_id,
        o.restaurant_id,
        o.courier_id,
                p.campaign_match_count,
        p.promo_attribution_status,
        p.campaign_promo_id,
        p.campaign_name,
        p.discount_type,
        p.campaign_discount_value,
        p.target_city,
        o.order_status,
        o.placed_at,
        o.subtotal_amount,
        o.delivery_fee,
        o.discount_amount,
        o.total_amount,
        o.successful_payment_amount,
        o.restaurant_commission_amount,
        coalesce(o.approved_refund_amount, 0) as approved_refund_amount,
        d.pickup_to_order_delivery_minutes,
        s.matching_shift_count,
        s.matched_shift_id,
        s.base_hourly_rate,
        s.peak_bonus_per_order,

        case
            when s.matching_shift_count = 0 then 'no_shift_match'
            when s.matching_shift_count > 1 then 'multiple_shift_matches'
            when d.pickup_to_order_delivery_minutes is null
                then 'missing_delivery_duration'
            else 'estimated_from_matched_shift'
        end as courier_labor_cost_status,

        case
            when s.matching_shift_count = 1
             and d.pickup_to_order_delivery_minutes is not null
            then cast(
                s.base_hourly_rate
                * d.pickup_to_order_delivery_minutes / 60.0
                as decimal(18, 2)
            )
        end as estimated_courier_labor_cost

    from orders o
    left join delivery d using (order_id)
    left join shift_match s using (order_id)
    left join promos p using (order_id)

)

select
    *,
    cast(
        restaurant_commission_amount + delivery_fee
        as decimal(18, 2)
    ) as platform_revenue_before_refunds,

    case
        when estimated_courier_labor_cost is not null
        then cast(
            restaurant_commission_amount
            + delivery_fee
            - approved_refund_amount
            - estimated_courier_labor_cost
            as decimal(18, 2)
        )
    end as partial_contribution_after_refunds_and_estimated_labor

from components