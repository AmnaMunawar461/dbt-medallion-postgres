{{
  config(
    materialized='ephemeral'
  )
}}

WITH bazaar_credit_prepaid AS (
    {{ get_payment_breakdown('CREDIT', 7) }}
),

opb_platform_fee AS (
    {{ get_order_pricing_breakdown('PLATFORM_FEE', 7) }}
),

opb_delivery_fee AS (
    {{ get_order_pricing_breakdown('DELIVERY', 7) }}
),

total_amount_for_items_after_discount AS (
    SELECT
        order_item.order_id,
        sum(order_item.amount_total::double precision) AS amount_total
    FROM {{ source('bazaar_order', 'order_item') }} order_item
    WHERE order_item.created_at >= (date_trunc('day', CURRENT_DATE - INTERVAL '7 days') - INTERVAL '05:00:00')
    GROUP BY order_item.order_id
),
bazaar_card_prepaid AS (
    {{ get_payment_breakdown('CARD', 7) }}
),

bazaar_coin_prepaid AS (
    {{ get_payment_breakdown('WALLET', 7) }}
),


bazaar_loyalty_points_prepaid AS (
    {{ get_payment_breakdown('LOYALTY_POINTS', 7) }}
),

bazaar_digital_payment_prepaid AS (
    {{ get_payment_breakdown('DIGITAL_PAYMENT', 7) }}
)

SELECT
    o.id AS order_id,
    o.order_number,
    COALESCE(afd.amount_total, 0::double precision) AS items_total,
    COALESCE(pf.amount, 0::real) AS platform_fee,
    COALESCE(df.amount, 0::real) AS delivery_fee,
    COALESCE(coin.amount_paid, 0::numeric) AS coin_paid,
    COALESCE(credit.amount_paid, 0::numeric) AS credit_paid,
    COALESCE(card.amount_paid, 0::numeric) AS card_paid,
    COALESCE(loyalty.amount_paid, 0) AS loyalty_paid,
    COALESCE(digital.amount_paid, 0) AS digital_paid,
    COALESCE(afd.amount_total, 0::double precision) + COALESCE(pf.amount, 0::real) + COALESCE(df.amount, 0::real) AS order_total,
    COALESCE(coin.amount_paid, 0::numeric) + COALESCE(credit.amount_paid, 0::numeric) + COALESCE(card.amount_paid, 0::numeric) + COALESCE(loyalty.amount_paid, 0::numeric) + COALESCE(digital.amount_paid, 0::numeric) AS total_prepaid
FROM {{ source('bazaar_order', 'order') }} o
LEFT JOIN total_amount_for_items_after_discount afd ON afd.order_id = o.id
LEFT JOIN opb_platform_fee pf ON pf.order_id = o.id
LEFT JOIN opb_delivery_fee df ON df.order_id = o.id
LEFT JOIN bazaar_coin_prepaid coin ON o.order_number = coin.reference_id
LEFT JOIN bazaar_credit_prepaid credit ON o.order_number = credit.reference_id
LEFT JOIN bazaar_card_prepaid card ON o.order_number = card.reference_id
LEFT JOIN bazaar_loyalty_points_prepaid loyalty ON o.order_number = loyalty.reference_id
LEFT JOIN bazaar_digital_payment_prepaid digital ON o.order_number = digital.reference_id
WHERE o.created_at >= (date_trunc('day', CURRENT_DATE - INTERVAL '7 days') - INTERVAL '05:00:00')
  AND o.organization_id = '7931660281019108183210'
