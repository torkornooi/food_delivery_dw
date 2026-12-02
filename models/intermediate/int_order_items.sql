-- One row per order and item (4,988 rows).
-- 23 order/item pairs appear twice in fp_orders. As in Milestone 2, I keep the lower
-- quantity, line_total and discount, so a line is never counted twice and sales are
-- never overstated.
-- A quantity of 99 is a placeholder (Milestone 2, Query 1), so quantity and sales_value
-- become NULL on those lines. The line itself stays, because the item was really ordered.
-- The tip is recorded once per order. A tip pays for the delivery, not the food, so each
-- line gets an equal share instead of a share by price.
WITH order_lines AS (
    -- The order-level columns are the same on every line of an order, so grouping by
    -- them does not split any pair.
    SELECT
        order_id,
        item_id,
        ordered_at,
        order_date,
        customer_id,
        restaurant_id,
        driver_id,
        payment_method,
        order_status,
        tip,
        MIN(quantity) AS quantity,
        MIN(line_total) AS line_total,
        MIN(discount) AS discount,
        ANY_VALUE(unit_price) AS unit_price
    FROM {{ ref('stg_orders') }}
    GROUP BY
        order_id, item_id, ordered_at, order_date, customer_id, restaurant_id,
        driver_id, payment_method, order_status, tip
)

SELECT
    order_id,
    item_id,
    ordered_at,
    order_date,
    customer_id,
    restaurant_id,
    driver_id,
    payment_method,
    order_status,
    unit_price,
    NULLIF(quantity, 99) AS quantity,
    IF(quantity = 99, NULL, line_total) AS sales_value,
    discount,
    tip / COUNT(*) OVER (PARTITION BY order_id) AS tip_share
FROM order_lines