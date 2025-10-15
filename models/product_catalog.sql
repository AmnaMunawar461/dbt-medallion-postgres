{{
  config(
    materialized='materialized_view',
    post_hook=[
      "CREATE UNIQUE INDEX IF NOT EXISTS item_id_idx ON {{this}} (item_id)",
      "GRANT SELECT ON {{ this }} TO reporting_user",
      "GRANT ALL ON {{ this }} TO postgres"
    ]
  )
}}


 WITH raw AS (
         SELECT p.id,
            p.title AS item_name,
            p.product_type,
            p.brand,
            c.name AS sub_category,
            c.id AS sub_category_id,
            COALESCE(cc.name, c.name) AS core_category,
            COALESCE(cc.id, c.id) AS core_category_id,
            b.id AS brand_id,
            b.name AS brand_name,
            COALESCE(NULLIF(pb.name, ''), NULLIF(b.parent_brand_name, ''), b.name) AS parent_brand_name,
            COALESCE(NULLIF(pb.id, ''), NULLIF(b.parent_brand_id, ''), b.id) AS parent_brand_id
           FROM {{ source('bazaar_catalog', 'product') }} p
             LEFT JOIN {{ source('bazaar_catalog', 'category_product') }} cp ON p.id = cp.product_id
             LEFT JOIN {{ source('bazaar_catalog', 'category') }} c ON cp.category_id = c.id
             LEFT JOIN {{ source('bazaar_catalog', 'category_hierarchy') }} ch ON c.id = ch.category_id
             LEFT JOIN {{ source('bazaar_catalog', 'category') }} cc ON ch.parent_category_id = cc.id
             LEFT JOIN {{ source('bazaar_catalog', 'brand') }} b ON p.brand = b.id
             LEFT JOIN {{ source('bazaar_catalog', 'brand') }} pb ON b.parent_brand_id = pb.id
        ), category_mapping AS (
         SELECT categories.core_category,
                CASE
                    WHEN categories.core_category IN ('Test category', 'test', 'test Cigarretess Nicotinee', 'Test') THEN 'testu'
                    WHEN categories.core_category = 'Canned and Bottled Goods' THEN 'Sauces'
                    WHEN categories.core_category = 'Cleaning' THEN 'Safai'
                    WHEN categories.core_category LIKE 'Pasta%' THEN 'Pasta & Noodles'
                    WHEN categories.core_category = 'Nashta' THEN 'Naashta'
                    WHEN categories.core_category = 'Dessert Essentials' THEN 'Meetha'
                    WHEN categories.core_category = 'Spices and Herbs' THEN 'Masala'
                    WHEN categories.core_category = 'DIY' OR categories.core_category LIKE 'Electronics%' THEN 'Electronics'
                    WHEN categories.core_category = 'Pulses' THEN 'Daal'
                    WHEN categories.core_category = 'Savoury' THEN 'Cooking Essentials'
                    WHEN categories.core_category LIKE 'Cigarettes%' THEN 'Cigarettes Aur Nicotine'
                    WHEN categories.core_category = 'Sugar' THEN 'Cheeni'
                    WHEN categories.core_category = 'Chai and Coffee' THEN 'Chai aur Coffee'
                    WHEN categories.core_category = 'Rice' THEN 'Chaawal'
                    WHEN categories.core_category = 'Flour' THEN 'Aata'
                    ELSE categories.core_category
                END AS mapped_core_category
           FROM ( SELECT DISTINCT raw.core_category
                   FROM raw) categories
        ), item_type_mapping AS (
         SELECT combinations.core_category,
            combinations.product_type,
                CASE
                    WHEN combinations.core_category IN ('Baby Care', 'Cigarettes', 'Personal Care', 'Safai', 'Pasta', 'Meetha', 'Sauces', 'Dairy', 'Stationery') THEN 'FMCG - Non-Food'
                    WHEN combinations.product_type = 'FMCG' THEN 'FMCG - Food'
                    ELSE combinations.product_type
                END AS mapped_item_type
           FROM ( SELECT DISTINCT raw.core_category,
                    raw.product_type
                   FROM raw
                  WHERE raw.core_category IS NOT NULL AND raw.product_type IS NOT NULL) combinations
        )
 SELECT DISTINCT r.id AS item_id,
    r.item_name,
    r.brand_id AS sub_brand_id,
    r.brand_name AS sub_brand,
    r.parent_brand_id AS brand_id,
    r.parent_brand_name AS brand,
    r.sub_category,
    r.sub_category_id,
    COALESCE(cm.mapped_core_category, r.core_category) AS core_category,
    r.core_category_id,
    COALESCE(itm.mapped_item_type, r.product_type) AS item_type
   FROM raw r
     LEFT JOIN category_mapping cm ON r.core_category = cm.core_category
     LEFT JOIN item_type_mapping itm ON r.core_category = itm.core_category AND r.product_type = itm.product_type
  ORDER BY r.id

