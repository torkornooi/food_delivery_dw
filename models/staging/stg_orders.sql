-- One row per stored order line (5,011 rows). Casing and types are fixed here.
-- The quantity 99 placeholder and the 23 repeated pairs are business rules, so they are
-- handled in int_order_items.
-- The customer, restaurant and item text copied onto each line is left out. The dimensions
-- read the master tables instead, which keeps the Round Rock line out of the star.
SELECT
    order_id,
    order_datetime AS ordered_at,
    DATE(order_datetime) AS order_date,
    customer_id,
    restaurant_id,
    driver_id,
    item_id,
    quantity,
    CAST(unit_price AS NUMERIC) AS unit_price,
    CAST(line_total AS NUMERIC) AS line_total,
    CAST(discount AS NUMERIC) AS discount,
    CAST(tip AS NUMERIC) AS tip,
    LOWER(payment_method) AS payment_method,
    LOWER(order_status) AS order_status
FROM {{ source('raw', 'fp_orders') }}