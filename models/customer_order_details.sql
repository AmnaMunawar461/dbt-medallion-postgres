{{
  config(
    materialized='materialized_view',
    post_hook=[
      "CREATE UNIQUE INDEX CONCURRENTLY IF NOT EXISTS idx_customer_order_whatsapp_order_id ON {{ this }} (order_id)",
      "CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_customer_order_whatsapp_phone ON {{ this }} (customer_phone_number)",
      "GRANT SELECT ON {{ this }} TO reporting_user",
      "GRANT ALL ON {{ this }} TO postgres"
    ],
    transaction=False
  )
}}

WITH delivery_window_cache AS (
    SELECT DISTINCT ON (o.id)
        o.id,
        {{ calculate_delivery_window_rounded('cds.estimated_arrival_time::timestamp with time zone', '90') }} AS delivery_window
    FROM {{ source('bazaar_order', 'order') }} o
    LEFT JOIN {{ ref('current_delivery_status') }} cds ON o.order_number = cds.order_number
    WHERE o.created_at >= (date_trunc('day', CURRENT_DATE - INTERVAL '7 days') - INTERVAL '05:00:00')
      AND o.organization_id = '7931660281019108183210'
    ORDER BY o.id
)

SELECT
    o.order_number,
    o.created_at + INTERVAL '05:00:00' AS order_created_at,
    o.id AS order_id,
    date(o.created_at + INTERVAL '05:00:00') AS order_date,
    date(o.expected_delivery_at + INTERVAL '05:00:00') AS order_expected_delivery_date,
    o.created_by_user,
    oc.customer_id,
    s.store_owner_name AS customer_name,
    oc.customer_phone_number,
    z.name AS order_delivery_address_city,

    CASE
        WHEN dwc.delivery_window  = '10:00 AM to 06:00 PM' AND o.status = 'CLOSED' AND o.fulfillment_status = 'FULLY_DELIVERED' THEN
            (to_char(o.updated_at + INTERVAL '05:00:00' - INTERVAL '01:30:00', 'HH12:MI AM') || ' - ') || to_char(o.updated_at + INTERVAL '05:00:00' + INTERVAL '01:30:00', 'HH12:MI AM')
        
        WHEN dwc.delivery_window = '10:00 AM to 06:00 PM' AND o.status = 'CANCELLED' THEN
            'Order cancel hone ki vaja se delivery time available nhi.'
        
        WHEN o.status = 'CLOSED' AND o.fulfillment_status = 'CANCELLED' AND o.is_locked = true AND cds.delivery_order_status = 'CANCELLED' AND cds.delivery_fulfillment_status = 'CANCELLED' THEN
            'Order return hone ki vaja se delivery time available nhi.'
        
        WHEN o.status = 'OPEN' AND (o.expected_delivery_at + INTERVAL '05:00:00')::date = CURRENT_DATE
             AND dwc.delivery_window <> '10:00 AM to 06:00 PM'
             AND dwc.delivery_window IS NOT NULL
             AND dwc.delivery_window LIKE '%-%'
             AND TRIM(split_part(dwc.delivery_window, ' - ', 2)) <> ''
             AND EXTRACT(epoch FROM CURRENT_TIME + INTERVAL '05:00:00') > EXTRACT(epoch FROM TRIM(split_part(dwc.delivery_window, ' - ', 2))::time) THEN
            ('Sorry, delivery time  ' || dwc.delivery_window) || ' ke according order late ho chuka hai, behtar support ke lie main apko customer specialist se connect kar rhi hun'
        
        WHEN o.status = 'OPEN' AND dwc.delivery_window = '10:00 AM to 06:00 PM'
             AND (o.expected_delivery_at + INTERVAL '05:00:00')::date = CURRENT_DATE
             AND (CURRENT_TIME + INTERVAL '05:00:00') > '18:00:00'::time THEN
            'Sorry, standard delivery time 10 AM - 6 PM, ke according order late ho chuka hai, behtar support ke lie main apko customer specialist se connect kar rhi hun'
        ELSE dwc.delivery_window
    END AS order_expected_delivery_window,

    CASE
        WHEN o.is_locked = true THEN false
        WHEN date(o.expected_delivery_at + INTERVAL '05:00:00') > (CURRENT_DATE + INTERVAL '1 day') THEN true
        WHEN date(o.expected_delivery_at + INTERVAL '05:00:00') = (CURRENT_DATE + INTERVAL '1 day') THEN
            CASE
                WHEN z.name IN ('Sialkot', 'Gujrat') THEN CURRENT_TIME < '20:00:00+00'::time
                ELSE CURRENT_TIME < '22:00:00+00'::time
            END
        ELSE false
    END AS is_order_editable,

    oc.customer_shipping_address AS order_delivery_address,

    CASE
        WHEN {{ get_order_channel('o.channel', 'o.assisted_by_user') }} = 'WEB_APP' THEN 'Ap ne yeh order hamari website se place kiya tha!'
        WHEN {{ get_order_channel('o.channel', 'o.assisted_by_user') }} = 'UNASSISTED_APP' THEN 'Ap ne yeh order hamari Bazaar App se kiya tha!'
        WHEN {{ get_order_channel('o.channel', 'o.assisted_by_user') }} = 'ASSISTED_APP' THEN 'Ap ne yeh order hamare numainde ki help se place kiya tha!'
        WHEN {{ get_order_channel('o.channel', 'o.assisted_by_user') }} = 'AGENT_APP' THEN 'Hamare order booker ne ap ke liye yeh order place kiya tha!'
        WHEN {{ get_order_channel('o.channel', 'o.assisted_by_user') }} = 'ADMIN_NUCLEUS' THEN 'Hamare head office team ne ap ke liye yeh special order place kiya tha!.'
        ELSE 'Order channel is unknown or not yet classified'
    END AS order_placement_source,

    round(fc.items_total::numeric, 2) AS total_amount_for_items_after_discount,
    round(fc.delivery_fee::numeric, 2) AS delivery_charges_order,
    round(fc.platform_fee::numeric, 2) AS platform_fee_order,
    round(fc.order_total::numeric, 2) AS total_amount_order,
    round((fc.order_total - fc.total_prepaid::double precision)::numeric, 2) AS amount_to_be_paid_at_time_of_delivery,
    round(fc.coin_paid, 2) AS amount_paid_through_coin_prepaid,
    round(fc.credit_paid, 2) AS amount_paid_through_bazaar_credit_prepaid,
    round(fc.card_paid, 2) AS amount_paid_through_card_prepaid,
    round(fc.loyalty_paid::numeric, 2) AS amount_paid_through_loyalty_points_prepaid,
    round(fc.digital_paid::numeric, 2) AS amount_paid_through_digital_payment_prepaid,
    CASE
        WHEN o.status = 'CANCELLED' THEN 'Sorry, ap ka order cancel ho gya hai, kia main apko customer specialist se connect karva dun?'
        WHEN o.status = 'OPEN' AND o.fulfillment_status = 'UNFULFILLED' AND o.is_locked = false THEN '{name}! Ap ka order confirmed hai aur expected time pe deliver hojae ga.'
        WHEN o.status = 'OPEN' AND o.fulfillment_status = 'PROCESSING' AND o.is_locked = true AND cds.delivery_order_status = 'PROGRESS' AND cds.delivery_fulfillment_status = 'NOT_FULFILLED' AND cds.tour_status = 'CREATED' THEN 'Good news! {name}, Ap ka order delivery ke liye ready hai.'
        WHEN o.status = 'OPEN' AND o.fulfillment_status = 'PROCESSING' AND o.is_locked = true AND cds.delivery_order_status = 'PROGRESS' AND cds.delivery_fulfillment_status = 'NOT_FULFILLED' AND cds.tour_status = 'ATTEMPTED' THEN 'Good news {name}! Ap ka order delivery ke liye nikal chuka hai. Hamara rider apko jald contact kare ga.'
        WHEN o.status = 'OPEN' AND o.fulfillment_status = 'UNFULFILLED' AND o.is_locked = true AND cds.delivery_order_status = 'NOT_ATTEMPTED' AND cds.delivery_fulfillment_status = 'NOT_FULFILLED' THEN 'Main muzrat chahti hun {name} — aj deliveries may issue aya hua hai. Hum dobara delivery plan kr rhy hain. Apko juld details share hojaingi'
        WHEN o.status = 'CLOSED' AND o.fulfillment_status = 'FULLY_DELIVERED' THEN '{name}! Ap ka order deliver ho gya hai! Umeed hai ap ko sab kuch pasand aya hoga.'
        WHEN o.status = 'CLOSED' AND o.fulfillment_status = 'PARTIAL_DELIVERED' THEN 'I see ke apka order incomplete deliver hoa hai. Immediate support ke lie main apko customer specialist se connect karva rahi hun.'
        WHEN o.status = 'CLOSED' AND o.fulfillment_status = 'FULLY_RETURNED' THEN 'Muazrat {name}, hamaray rider ne aapka order deliver karne ki koshish ki lekin ye order return ho gaya hai. Aap fikr na karein - main abhi aapko hamaray customer service specialist se connect kar rahi hoon jo foran aapki madad kareinge'
        WHEN o.status = 'CLOSED' AND o.fulfillment_status = 'CANCELLED' AND o.is_locked = true AND cds.delivery_order_status = 'CANCELLED' AND cds.delivery_fulfillment_status = 'CANCELLED' THEN 'Muazrat {name}, hamaray rider ne aapka order deliver karne ki koshish ki lekin location na milnay aur phone par bhi rabta nahi honey ki wajah sey, ye order return ho gaya hai. Aap fikr na karein - main abhi aapko hamaray customer service specialist se connect kar rahi hoon jo foran aapki madad kareinge'
        ELSE 'Apka order abhi process ho rha hai.'
    END AS order_status,

    delivery_dates.order_allowed_delivery_date,

    jsonb_agg(DISTINCT jsonb_build_object(
        'item_name', ic.item_name,
        'quantity_ordered', ic.quantity::text,
        'item_price_unit', to_char(ic.amount_per_unit, 'FM999999990.00'),
        'discount_per_unit', to_char(ic.discount_per_unit, 'FM999999990.00'),
        'item_price_unit_post_discount', to_char(ic.amount_per_unit - ic.discount_per_unit, 'FM999999990.00'),
        'item_total_before_discount', to_char(ic.total_before_discount, 'FM999999990.00'),
        'total_discount', to_char(ic.total_item_discount, 'FM999999990.00'),
        'item_total_post_discount', to_char(ic.total_after_discount, 'FM999999990.00'),
        'item_core_category', ic.core_category,
        'item_sub_category', ic.sub_category,
        'item_brand', ic.brand,
        'brand_id', ic.brand_id,
        'item_id', ic.item_id,
        'item_sub_brand', ic.sub_brand,
        'item_type', ic.item_type
    )) AS order_items,

    o.status

FROM {{ source('bazaar_order', 'order') }} o
JOIN delivery_window_cache dwc ON dwc.id = o.id
JOIN {{ ref('item_calculations') }} ic ON ic.order_id = o.id
JOIN {{ source('bazaar_order', 'order_customer') }} oc ON oc.order_id = o.id
LEFT JOIN {{ source('bazaar_zone', 'zone') }} z ON oc.customer_city_id = z.id
LEFT JOIN {{ source('bazaar_customer', 'store') }} s ON s.store_phone_number = oc.customer_phone_number
JOIN {{ ref('financial_calculations') }} fc ON fc.order_id = o.id
LEFT JOIN {{ ref('current_delivery_status') }} cds ON o.order_number = cds.order_number
LEFT JOIN {{ ref('delivery_dates') }} delivery_dates ON delivery_dates.order_id = o.id

WHERE o.created_at >= (date_trunc('day', CURRENT_DATE - INTERVAL '7 days') - INTERVAL '05:00:00')
  AND o.organization_id = '7931660281019108183210'
  AND s.organization_id = '7931660281019108183210'
  AND oc.customer_phone_number IS NOT NULL

GROUP BY
    o.order_number, o.id, o.created_at, o.expected_delivery_at, o.created_by_user,
    oc.customer_id, s.store_owner_name, oc.customer_phone_number, z.name, o.is_locked,
    delivery_dates.order_allowed_delivery_date, cds.estimated_arrival_time,
    oc.customer_shipping_address, o.channel, o.assisted_by_user, fc.items_total,
    fc.platform_fee, fc.delivery_fee, fc.order_total, fc.coin_paid, fc.credit_paid,
    fc.card_paid, fc.loyalty_paid, fc.digital_paid,
    fc.total_prepaid, cds.tour_status, o.status, o.fulfillment_status,
    cds.delivery_order_status, cds.delivery_fulfillment_status, dwc.delivery_window
