-- Type 1 item dimension: one row per menu item (214 rows), including item 51,
-- which was never ordered.
SELECT
    TO_HEX(MD5(CAST(i.item_id AS STRING))) AS item_key,
    i.item_id,
    i.item_name,
    i.item_category,
    i.base_price,
    r.restaurant_name,
    r.cuisine
FROM {{ ref('stg_menu_items') }} AS i
LEFT JOIN {{ ref('stg_restaurants') }} AS r
    ON i.restaurant_id = r.restaurant_id