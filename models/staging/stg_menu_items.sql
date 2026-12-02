-- One row per menu item (214 rows).
SELECT
    item_id,
    restaurant_id,
    item_name,
    item_category,
    CAST(base_price AS NUMERIC) AS base_price
FROM {{ source('raw', 'fp_menu_items') }}