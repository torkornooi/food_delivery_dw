-- One row per driver: the city of the restaurants they deliver for most.
-- fp_drivers only has a broad region, and in Milestone 2 (Query 6) I had to work out each
-- driver's city from the orders. This does it once, so every query can use it.
WITH driver_city_orders AS (
    SELECT
        o.driver_id,
        r.city,
        COUNT(DISTINCT o.order_id) AS orders,
        ROW_NUMBER() OVER (
            PARTITION BY o.driver_id
            ORDER BY COUNT(DISTINCT o.order_id) DESC, r.city
        ) AS city_rank
    FROM {{ ref('stg_orders') }} AS o
    INNER JOIN {{ ref('stg_restaurants') }} AS r
        ON o.restaurant_id = r.restaurant_id
    GROUP BY o.driver_id, r.city
)

SELECT
    driver_id,
    city AS main_city
FROM driver_city_orders
WHERE city_rank = 1