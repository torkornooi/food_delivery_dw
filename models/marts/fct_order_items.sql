-- Grain: one row per menu item on one customer order (4,988 rows).
-- Customer and restaurant join on the version that was valid on the order date.
-- LEFT JOINs, so a missing dimension row leaves a NULL key for the tests to catch
-- instead of silently dropping the line.
SELECT
    TO_HEX(MD5(CONCAT(CAST(oi.order_id AS STRING), '-', CAST(oi.item_id AS STRING)))) AS order_item_key,
    oi.order_date AS order_date_key,
    c.customer_key,
    r.restaurant_key,
    i.item_key,
    d.driver_key,
    oi.order_id,        -- degenerate dimension
    oi.order_status,    -- degenerate dimension
    oi.payment_method,  -- degenerate dimension
    oi.quantity,
    oi.sales_value,
    oi.discount,
    oi.sales_value * r.commission_rate AS commission_earned,
    oi.tip_share
FROM {{ ref('int_order_items') }} AS oi
LEFT JOIN {{ ref('dim_customer') }} AS c
    ON oi.customer_id = c.customer_id
    AND oi.order_date >= c.valid_from
    AND oi.order_date < c.valid_to
LEFT JOIN {{ ref('dim_restaurant') }} AS r
    ON oi.restaurant_id = r.restaurant_id
    AND oi.order_date >= r.valid_from
    AND oi.order_date < r.valid_to
LEFT JOIN {{ ref('dim_item') }} AS i
    ON oi.item_id = i.item_id
LEFT JOIN {{ ref('dim_driver') }} AS d
    ON oi.driver_id = d.driver_id