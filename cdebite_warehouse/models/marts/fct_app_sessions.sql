{{ config(materialized='table') }}

with events as (

    select
        cast(session_id as varchar) as session_id,
        cast(user_id as varchar) as user_id,
        cast(order_id as varchar) as order_id,
        lower(trim(event_name)) as event_name,
        try_cast(event_timestamp as timestamp) as event_timestamp,
        city,
        device_platform
    from {{ ref('stg_app_events') }}

)

select
    session_id,
    max(user_id) as user_id,
    max(order_id) as order_id,
    max(city) as city,
    max(device_platform) as device_platform,
    count(*) as event_count,

    min(event_timestamp) as first_event_at,
    max(event_timestamp) as last_event_at,

    max(case when event_name = 'app_opened' then 1 else 0 end) as has_app_opened,
    max(case when event_name = 'restaurant_viewed' then 1 else 0 end) as has_restaurant_viewed,
    max(case when event_name = 'item_added' then 1 else 0 end) as has_item_added,
    max(case when event_name = 'checkout_started' then 1 else 0 end) as has_checkout_started,
    max(case when event_name = 'order_placed' then 1 else 0 end) as has_order_placed,

    min(case when event_name = 'app_opened' then event_timestamp end) as app_opened_at,
    min(case when event_name = 'restaurant_viewed' then event_timestamp end) as restaurant_viewed_at,
    min(case when event_name = 'item_added' then event_timestamp end) as item_added_at,
    min(case when event_name = 'checkout_started' then event_timestamp end) as checkout_started_at,
    min(case when event_name = 'order_placed' then event_timestamp end) as order_placed_at

from events
where session_id is not null
group by session_id