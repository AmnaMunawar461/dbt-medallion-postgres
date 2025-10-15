{{
  config(
    materialized='ephemeral'
  )
}}

SELECT
    oi.order_id,
    oi.item_id,
    oi.item_name,
    oi.quantity,
    oi.amount_per_unit,
    {{ calc_item_discount('oi.amount_additional_discount::double precision', 'oi.amount_item_discount::double precision', 'oi.quantity::double precision') }} AS total_item_discount,
    {{ calc_item_discount('oi.amount_additional_discount::double precision', 'oi.amount_item_discount::double precision', 'oi.quantity::double precision') }} / COALESCE(NULLIF(oi.quantity, 0)::numeric, 1.0)::double precision AS discount_per_unit,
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
WHERE oi.created_at >= (date_trunc('day', CURRENT_DATE - INTERVAL '7 days') - INTERVAL '05:00:00')
