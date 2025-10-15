{{
  config(
    materialized='ephemeral'
  )
}}

WITH delivery_tracking_history AS (
    SELECT
        pto.order_number,
        pto.order_status AS delivery_order_status,
        pto.fulfillment_status AS delivery_fulfillment_status,
        pto.estimated_arrival_time + INTERVAL '05:00:00' AS estimated_arrival_time,
        pt.tour_status,
        row_number() OVER (PARTITION BY pto.order_number ORDER BY pto.updated_at DESC) AS recency_rank,
        count(*) OVER (PARTITION BY pto.order_number) AS total_tracking_updates
    FROM {{ source('bazaar_fulfilment', 'plan_tour_order') }} pto
    JOIN {{ source('bazaar_fulfilment', 'plan_tour') }} pt ON pto.plan_tour_id = pt.id
    WHERE pto.created_at >= (date_trunc('day', CURRENT_DATE - INTERVAL '7 days') - INTERVAL '05:00:00')
)

SELECT
    order_number,
    delivery_order_status,
    delivery_fulfillment_status,
    estimated_arrival_time,
    recency_rank,
    total_tracking_updates,
    tour_status
FROM delivery_tracking_history
WHERE recency_rank = 1
