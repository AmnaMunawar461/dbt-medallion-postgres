{{
  config(
    materialized='ephemeral'
  )
}}

SELECT
    o.id AS order_id,
    CASE
        WHEN o.status = 'CANCELLED' THEN '["Mazrat apka order cancel ho chuka hai, ab delivery date change karna mumkin nahi."]'::jsonb
        WHEN o.status = 'CLOSED' AND o.fulfillment_status = 'CANCELLED' THEN '["Mazrat, aapka order delivery ke waqt return ho gaya hai, isliye ab delivery date change karna possible nahi hai."]'::jsonb
        WHEN o.status = 'CLOSED' THEN '["Order deliver ho chuka hai, delivery date change nahi ho sakti."]'::jsonb
        WHEN o.is_locked = true AND o.status = 'OPEN' THEN '["Order delivery ke liye ready hai, isliye delivery date change nahi ho sakti."]'::jsonb
        WHEN lower(z.name) = ANY (ARRAY['karachi', 'lahore', 'islamabad', 'sialkot']) THEN
            {{ calculate_toggle_delivery_dates('o.created_at::timestamp with time zone', 'o.expected_delivery_at::timestamp with time zone', 'ARRAY[0]', '6', "ARRAY['2025-09-06'::date]") }}
        WHEN lower(z.name) = ANY (ARRAY['multan', 'faisalabad', 'gujranwala', 'jhang']) THEN
            {{ calculate_toggle_delivery_dates('o.created_at::timestamp with time zone', 'o.expected_delivery_at::timestamp with time zone', 'ARRAY[5]', '6', "ARRAY['2025-09-06'::date]") }}
        ELSE
            {{ calculate_toggle_delivery_dates('o.created_at::timestamp with time zone', 'o.expected_delivery_at::timestamp with time zone', 'ARRAY[0, 5]', '8', "ARRAY['2025-09-06'::date]") }}
    END AS order_allowed_delivery_date
FROM {{ source('bazaar_order', 'order') }} o
JOIN {{ source('bazaar_order', 'order_customer') }} oc ON oc.order_id = o.id
LEFT JOIN {{ source('bazaar_zone', 'zone') }} z ON oc.customer_city_id = z.id
WHERE oc.customer_phone_number IS NOT NULL
  AND o.created_at >= (date_trunc('day', CURRENT_DATE - INTERVAL '7 days') - INTERVAL '05:00:00')
  AND o.organization_id = '7931660281019108183210'