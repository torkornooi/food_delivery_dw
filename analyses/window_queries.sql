SELECT customer_key, customer_id, first_name, last_name, loyalty_tier,
       valid_from, valid_to, is_current
FROM fp_dw.dim_customer
WHERE customer_id = 47;

SELECT customer_id, loyalty_tier, dbt_valid_from, dbt_valid_to
FROM fp_dw.snap_customers
WHERE customer_id = 47;


-- Final Project, Milestone 3: window function queries on the star schema
-- All three read the dbt marts in fp_dw, not the raw tables.


-- Query 1: Who earns the most in tips within each vehicle type?
-- A bike and a car don't do the same work, so the fair comparison is inside each vehicle group. PARTITION BY vehicle_type restarts the ranking for each group, and driver_name breaks any tie so the result is always the same.

WITH driver_tips AS (
    SELECT
        d.driver_id,
        d.driver_name,
        d.vehicle_type,
        d.main_city,
        COUNT(DISTINCT f.order_id) AS delivered_orders,
        COUNT(DISTINCT IF(f.tip_share IS NULL, f.order_id, NULL)) AS orders_no_tip_recorded,
        ROUND(SUM(f.tip_share), 2) AS total_tips
    FROM fp_dw.fct_order_items AS f
    INNER JOIN fp_dw.dim_driver AS d
        ON f.driver_key = d.driver_key
    WHERE f.order_status = 'delivered'
    GROUP BY d.driver_id, d.driver_name, d.vehicle_type, d.main_city
),

ranked AS (
    SELECT
        *,
        ROW_NUMBER() OVER (
            PARTITION BY vehicle_type
            ORDER BY total_tips DESC, driver_name
        ) AS rank_in_vehicle
    FROM driver_tips
)

SELECT
    vehicle_type,
    driver_name,
    main_city,
    delivered_orders,
    orders_no_tip_recorded,
    total_tips,
    ROUND(SAFE_DIVIDE(total_tips, delivered_orders - orders_no_tip_recorded), 2) AS tip_per_recorded_order
FROM ranked
WHERE rank_in_vehicle = 1
ORDER BY total_tips DESC;


-- Query 2: Which customers without a phone number should we contact first to collect one, and how much of that group's deliveries does each contact cover?
-- No partition, because this is one contact list. ROW_NUMBER with customer_id as a tie-break gives the list a fixed order. The ROWS frame adds one customer at a time, and SUM() OVER () gives the whole group's deliveries before the list is cut to ten. I group by customer_id and Type 1 columns only, so a customer whose city changed (Type 2) still shows up as one person.

WITH no_phone_customers AS (
    SELECT
        c.customer_id,
        c.first_name,
        c.last_name,
        c.contact_status,
        COUNT(DISTINCT f.order_id) AS deliveries
    FROM fp_dw.fct_order_items AS f
    INNER JOIN fp_dw.dim_customer AS c
        ON f.customer_key = c.customer_key
    WHERE f.order_status = 'delivered'
      AND c.contact_status <> 'Phone on file'
    GROUP BY c.customer_id, c.first_name, c.last_name, c.contact_status
),

contact_list AS (
    SELECT
        *,
        ROW_NUMBER() OVER (ORDER BY deliveries DESC, customer_id) AS contact_order,
        SUM(deliveries) OVER (
            ORDER BY deliveries DESC, customer_id
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        ) AS deliveries_covered,
        SUM(deliveries) OVER () AS all_no_phone_deliveries
    FROM no_phone_customers
)

SELECT
    contact_order,
    first_name,
    last_name,
    contact_status,
    deliveries,
    deliveries_covered,
    ROUND(100 * deliveries_covered / all_no_phone_deliveries, 1) AS pct_covered
FROM contact_list
WHERE contact_order <= 10
ORDER BY contact_order;


-- Query 3: Is each loyalty tier worth more to us than the tier below it?
-- Tiers have a natural order (Bronze, Silver, Gold), so LAG over that order compares each tier with the one beneath it. No partition, because there is one ladder.
-- The platform average is total commission over every customer, taken with a window over the grouped rows, so it is not an average of three averages.
-- loyalty_tier is Type 2, so each order counts in the tier the customer had when ordering.
WITH customer_commission AS (
    SELECT
        c.customer_id,
        c.loyalty_tier,
        SUM(f.commission_earned) AS commission
    FROM fp_dw.fct_order_items AS f
    INNER JOIN fp_dw.dim_customer AS c
        ON f.customer_key = c.customer_key
    WHERE f.order_status = 'delivered'
    GROUP BY c.customer_id, c.loyalty_tier
),

tiers AS (
    SELECT
        loyalty_tier,
        CASE loyalty_tier WHEN 'Bronze' THEN 1 WHEN 'Silver' THEN 2 WHEN 'Gold' THEN 3 END AS tier_order,
        COUNT(*) AS customers,
        SUM(commission) AS commission,
        AVG(commission) AS commission_per_customer,
        SUM(SUM(commission)) OVER () / SUM(COUNT(*)) OVER () AS platform_per_customer
    FROM customer_commission
    GROUP BY loyalty_tier
)

SELECT
    loyalty_tier,
    customers,
    ROUND(commission, 2) AS commission,
    ROUND(commission_per_customer, 2) AS commission_per_customer,
    ROUND(
        commission_per_customer - LAG(commission_per_customer) OVER (ORDER BY tier_order),
        2
    ) AS vs_tier_below,
    ROUND(commission_per_customer - platform_per_customer, 2) AS vs_platform_average
FROM tiers
ORDER BY tier_order;


