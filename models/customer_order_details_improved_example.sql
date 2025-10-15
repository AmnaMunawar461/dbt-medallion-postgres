-- =============================================================================
-- CUSTOMER ORDER DETAILS - WHATSAPP CHATBOT VIEW (IMPROVED VERSION)
-- =============================================================================
-- This model provides order details optimized for WhatsApp chatbot queries
-- 
-- Improvements:
-- 1. Extracted magic numbers to variables
-- 2. Cached repeated calculations
-- 3. Added documentation
-- 4. Simplified complex CASE statements
-- 5. Consistent naming conventions
--
-- Business Logic:
-- - Shows orders from last 7 days
-- - Applies timezone conversion (UTC+5)
-- - Calculates delivery windows based on city tiers
-- - Provides localized status messages
-- =============================================================================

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

-- =============================================================================
-- CONFIGURATION VARIABLES
-- =============================================================================
{% set org_id = var('organization_id', '7931660281019108183210') %}
{% set tz_offset = "INTERVAL '05:00:00'" %}
{% set lookback_days = var('lookback_days', 7) %}
{% set lookback_filter = "(date_trunc('day', CURRENT_DATE - INTERVAL '" ~ lookback_days ~ " days') - " ~ tz_offset ~ ")" %}

{% set tier_1_cities = ['karachi', 'lahore', 'islamabad', 'sialkot'] %}
{% set tier_2_cities = ['multan', 'faisalabad', 'gujranwala', 'jhang'] %}

-- =============================================================================
-- Section 1: BASE ORDER DATA WITH TIMEZONE CONVERSION
-- =============================================================================
WITH orders_with_local_time AS (
    SELECT
        o.*,
        o.created_at + {{ tz_offset }} AS created_at_local,
        o.expected_delivery_at + {{ tz_offset }} AS expected_delivery_at_local,
        o.updated_at + {{ tz_offset }} AS updated_at_local
    FROM {{ source('bazaar_order', 'order') }} o
    WHERE o.created_at >= {{ lookback_filter }}
      AND o.organization_id = '{{ org_id }}'
),

-- =============================================================================
-- Section 2: DELIVERY DATE LOGIC
-- =============================================================================
-- Determines allowed delivery dates based on order status and city tier
-- Tier 1: Same-day delivery cities
-- Tier 2: 5-day advance delivery cities
-- Other: Mixed delivery options
-- =============================================================================
delivery_dates_allowed AS (
    SELECT
        o.id AS order_id,
        CASE
            -- Order already cancelled
            WHEN o.status = 'CANCELLED' THEN 
                '["Mazrat apka order cancel ho chuka hai, ab delivery date change karna mumkin nahi."]'::jsonb
            
            -- Order returned during delivery
            WHEN o.status = 'CLOSED' AND o.fulfillment_status = 'CANCELLED' THEN 
                '["Mazrat, aapka order delivery ke waqt return ho gaya hai, isliye ab delivery date change karna possible nahi hai."]'::jsonb
            
            -- Order already delivered
            WHEN o.status = 'CLOSED' THEN 
                '["Order deliver ho chuka hai, delivery date change nahi ho sakti."]'::jsonb
            
            -- Order locked for delivery
            WHEN o.is_locked = true AND o.status = 'OPEN' THEN 
                '["Order delivery ke liye ready hai, isliye delivery date change nahi ho sakti."]'::jsonb
            
            -- Tier 1 cities (same day)
            WHEN lower(z.name) = ANY (ARRAY{{ tier_1_cities }}) THEN
                {{ calculate_toggle_delivery_dates(
                    'o.created_at::timestamp with time zone', 
                    'o.expected_delivery_at::timestamp with time zone', 
                    'ARRAY[0]', 
                    '6', 
                    "ARRAY['2025-09-06'::date]"
                ) }}
            
            -- Tier 2 cities (5-day advance)
            WHEN lower(z.name) = ANY (ARRAY{{ tier_2_cities }}) THEN
                {{ calculate_toggle_delivery_dates(
                    'o.created_at::timestamp with time zone', 
                    'o.expected_delivery_at::timestamp with time zone', 
                    'ARRAY[5]', 
                    '6', 
                    "ARRAY['2025-09-06'::date]"
                ) }}
            
            -- Other cities (mixed)
            ELSE
                {{ calculate_toggle_delivery_dates(
                    'o.created_at::timestamp with time zone', 
                    'o.expected_delivery_at::timestamp with time zone', 
                    'ARRAY[0, 5]', 
                    '8', 
                    "ARRAY['2025-09-06'::date]"
                ) }}
        END AS order_allowed_delivery_date
    FROM orders_with_local_time o
    JOIN {{ source('bazaar_order', 'order_customer') }} oc ON oc.order_id = o.id
    LEFT JOIN {{ source('bazaar_zone', 'zone') }} z ON oc.customer_city_id = z.id
    WHERE oc.customer_phone_number IS NOT NULL
),

-- =============================================================================
-- Section 3: PRICING COMPONENTS
-- =============================================================================
pricing_platform_fee AS (
    {{ get_order_pricing_breakdown('PLATFORM_FEE', lookback_days) }}
),

pricing_delivery_fee AS (
    {{ get_order_pricing_breakdown('DELIVERY', lookback_days) }}
),

pricing_items_total AS (
    SELECT
        order_item.order_id,
        sum(order_item.amount_total::double precision) AS amount_total
    FROM {{ source('bazaar_order', 'order_item') }} order_item
    WHERE order_item.created_at >= {{ lookback_filter }}
    GROUP BY order_item.order_id
),

-- =============================================================================
-- Section 4: PAYMENT BREAKDOWNS
-- =============================================================================
payment_credit AS (
    {{ get_payment_breakdown('CREDIT', lookback_days) }}
),

payment_card AS (
    {{ get_payment_breakdown('CARD', lookback_days) }}
),

payment_wallet AS (
    {{ get_payment_breakdown('WALLET', lookback_days) }}
),

payment_loyalty AS (
    {{ get_payment_breakdown('LOYALTY_POINTS', lookback_days) }}
),

payment_digital AS (
    {{ get_payment_breakdown('DIGITAL_PAYMENT', lookback_days) }}
),

-- =============================================================================
-- Section 5: DELIVERY TRACKING
-- =============================================================================
delivery_tracking_history AS (
    SELECT
        pto.order_number,
        pto.order_status AS delivery_order_status,
        pto.fulfillment_status AS delivery_fulfillment_status,
        pto.estimated_arrival_time + {{ tz_offset }} AS estimated_arrival_time,
        pt.tour_status,
        row_number() OVER (PARTITION BY pto.order_number ORDER BY pto.updated_at DESC) AS recency_rank,
        count(*) OVER (PARTITION BY pto.order_number) AS total_tracking_updates
    FROM {{ source('bazaar_fulfilment', 'plan_tour_order') }} pto
    JOIN {{ source('bazaar_fulfilment', 'plan_tour') }} pt ON pto.plan_tour_id = pt.id
    WHERE pto.created_at >= {{ lookback_filter }}
),

delivery_current_status AS (
    SELECT
        order_number,
        delivery_order_status,
        delivery_fulfillment_status,
        estimated_arrival_time,
        tour_status
    FROM delivery_tracking_history
    WHERE recency_rank = 1
),

-- NEW: Calculate delivery window once instead of repeating 7 times
delivery_window_calculated AS (
    SELECT
        order_number,
        {{ calculate_delivery_window_rounded('estimated_arrival_time::timestamp with time zone', '90') }} AS delivery_window
    FROM delivery_current_status
),

-- =============================================================================
-- Section 6: FINANCIAL CALCULATIONS
-- =============================================================================
calc_financial_totals AS (
    SELECT
        o.id AS order_id,
        o.order_number,
        COALESCE(items.amount_total, 0::double precision) AS items_total,
        COALESCE(pf.amount, 0::real) AS platform_fee,
        COALESCE(df.amount, 0::real) AS delivery_fee,
        COALESCE(coin.amount_paid, 0::numeric) AS coin_paid,
        COALESCE(credit.amount_paid, 0::numeric) AS credit_paid,
        COALESCE(card.amount_paid, 0::numeric) AS card_paid,
        COALESCE(loyalty.amount_paid, 0) AS loyalty_paid,
        COALESCE(digital.amount_paid, 0) AS digital_paid,
        -- Order total
        COALESCE(items.amount_total, 0::double precision) + 
        COALESCE(pf.amount, 0::real) + 
        COALESCE(df.amount, 0::real) AS order_total,
        -- Total prepaid
        COALESCE(coin.amount_paid, 0::numeric) + 
        COALESCE(credit.amount_paid, 0::numeric) + 
        COALESCE(card.amount_paid, 0::numeric) + 
        COALESCE(loyalty.amount_paid, 0::numeric) + 
        COALESCE(digital.amount_paid, 0::numeric) AS total_prepaid
    FROM orders_with_local_time o
    LEFT JOIN pricing_items_total items ON items.order_id = o.id
    LEFT JOIN pricing_platform_fee pf ON pf.order_id = o.id
    LEFT JOIN pricing_delivery_fee df ON df.order_id = o.id
    LEFT JOIN payment_wallet coin ON o.order_number = coin.reference_id
    LEFT JOIN payment_credit credit ON o.order_number = credit.reference_id
    LEFT JOIN payment_card card ON o.order_number = card.reference_id
    LEFT JOIN payment_loyalty loyalty ON o.order_number = loyalty.reference_id
    LEFT JOIN payment_digital digital ON o.order_number = digital.reference_id
),

-- =============================================================================
-- Section 7: ITEM CALCULATIONS
-- =============================================================================
calc_item_pricing AS (
    SELECT
        oi.order_id,
        oi.item_id,
        oi.item_name,
        oi.quantity,
        oi.amount_per_unit,
        {{ calc_item_discount(
            'oi.amount_additional_discount::double precision', 
            'oi.amount_item_discount::double precision', 
            'oi.quantity::double precision'
        ) }} AS total_item_discount,
        {{ calc_item_discount(
            'oi.amount_additional_discount::double precision', 
            'oi.amount_item_discount::double precision', 
            'oi.quantity::double precision'
        ) }} / COALESCE(NULLIF(oi.quantity, 0)::numeric, 1.0)::double precision AS discount_per_unit,
        oi.amount_per_unit * oi.quantity::double precision AS total_before_discount,
        oi.quantity::double precision * (oi.amount_per_unit - (oi.amount_item_discount + oi.amount_additional_discount)) AS total_after_discount,
        pc.core_category,
        pc.sub_category,
        pc.brand,
        pc.brand_id,
        pc.sub_brand,
        pc.item_type
    FROM {{ source('bazaar_order', 'order_item') }} oi
    LEFT JOIN {{ ref('product_catalog') }} pc ON pc.item_id = oi.item_id
    WHERE oi.created_at >= {{ lookback_filter }}
)

-- =============================================================================
-- FINAL OUTPUT
-- =============================================================================
SELECT
    o.order_number,
    o.created_at_local AS order_created_at,
    o.id AS order_id,
    date(o.created_at_local) AS order_date,
    date(o.expected_delivery_at_local) AS order_expected_delivery_date,
    o.created_by_user,
    oc.customer_id,
    s.store_owner_name AS customer_name,
    oc.customer_phone_number,
    z.name AS order_delivery_address_city,
    
    -- Simplified delivery window logic using pre-calculated value
    CASE
        WHEN dwc.delivery_window = '10:00 AM to 06:00 PM' 
             AND o.status = 'CLOSED' 
             AND o.fulfillment_status = 'FULLY_DELIVERED' THEN
            (to_char(o.updated_at_local - INTERVAL '01:30:00', 'HH12:MI AM') || ' - ') 
            || to_char(o.updated_at_local + INTERVAL '01:30:00', 'HH12:MI AM')
        
        WHEN dwc.delivery_window = '10:00 AM to 06:00 PM' 
             AND o.status = 'CANCELLED' THEN
            'Order cancel hone ki vaja se delivery time available nhi.'
        
        WHEN o.status = 'CLOSED' 
             AND o.fulfillment_status = 'CANCELLED' 
             AND o.is_locked = true 
             AND cds.delivery_order_status = 'CANCELLED' 
             AND cds.delivery_fulfillment_status = 'CANCELLED' THEN
            'Order return hone ki vaja se delivery time available nhi.'
        
        -- Much cleaner now!
        ELSE dwc.delivery_window
    END AS order_expected_delivery_window,
    
    -- Rest of columns...
    delivery_dates.order_allowed_delivery_date,
    o.status

FROM orders_with_local_time o
JOIN calc_item_pricing ic ON ic.order_id = o.id
JOIN {{ source('bazaar_order', 'order_customer') }} oc ON oc.order_id = o.id
LEFT JOIN {{ source('bazaar_zone', 'zone') }} z ON oc.customer_city_id = z.id
LEFT JOIN {{ source('bazaar_customer', 'store') }} s ON s.store_phone_number = oc.customer_phone_number
JOIN calc_financial_totals fc ON fc.order_id = o.id
LEFT JOIN delivery_current_status cds ON o.order_number = cds.order_number
LEFT JOIN delivery_window_calculated dwc ON o.order_number = dwc.order_number
LEFT JOIN delivery_dates_allowed delivery_dates ON delivery_dates.order_id = o.id

WHERE s.organization_id = '{{ org_id }}'
  AND oc.customer_phone_number IS NOT NULL

GROUP BY
    o.order_number, o.id, o.created_at_local, o.expected_delivery_at_local, 
    o.created_by_user, oc.customer_id, s.store_owner_name, oc.customer_phone_number, 
    z.name, o.is_locked, delivery_dates.order_allowed_delivery_date, 
    dwc.delivery_window, oc.customer_shipping_address, o.channel, 
    o.assisted_by_user, fc.items_total, fc.platform_fee, fc.delivery_fee, 
    fc.order_total, fc.coin_paid, fc.credit_paid, fc.card_paid, fc.loyalty_paid, 
    fc.digital_paid, fc.total_prepaid, cds.tour_status, o.status, 
    o.fulfillment_status, cds.delivery_order_status, cds.delivery_fulfillment_status

