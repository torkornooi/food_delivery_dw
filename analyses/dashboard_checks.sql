-- Dashboard checks: each query rebuilds one set of numbers on the Power BI dashboard.
-- Run them in BigQuery against fp_dw. The expected values are for all cities and all vehicles
-- (no slicer selected). If Power BI shows something else, the DAX is wrong, not the star.


-- 1. KPI cards.
-- Expect: 87,164.99 delivered sales, 2,303 delivered orders, 13,705.84 commission, 5,803.00 tips.
SELECT
    ROUND(SUM(sales_value), 2) AS delivered_sales,
    COUNT(DISTINCT order_id) AS delivered_orders,
    ROUND(SUM(commission_earned), 2) AS commission_earned,
    ROUND(SUM(tip_share), 2) AS tips
FROM fp_dw.fct_order_items
WHERE order_status = 'delivered';


-- 2. Commission per customer by loyalty tier, and the platform average line.
-- Expect: Bronze 67.02, Silver 71.14, Gold 67.11, Platform 68.53.
-- A customer counts under the tier they had when ordering, and only if they have a delivered order.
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
)

SELECT
    loyalty_tier,
    ROUND(SUM(commission) / COUNT(DISTINCT customer_id), 2) AS commission_per_customer
FROM customer_commission
GROUP BY loyalty_tier

UNION ALL

SELECT
    'Platform',
    ROUND(SUM(commission) / COUNT(DISTINCT customer_id), 2)
FROM customer_commission;


-- 3. Top 10 drivers by tips.
-- Expect: Nora Rossi 402.00 (Scooter), Cole Patel 401.50 (Bike), Ella Reed 348.50 (Car) at the top.
SELECT
    d.driver_name,
    d.vehicle_type,
    ROUND(SUM(f.tip_share), 2) AS tips
FROM fp_dw.fct_order_items AS f
INNER JOIN fp_dw.dim_driver AS d
    ON f.driver_key = d.driver_key
WHERE f.order_status = 'delivered'
GROUP BY d.driver_name, d.vehicle_type
ORDER BY tips DESC, d.driver_name
LIMIT 10;


-- 4. Delivered orders by contact status.
-- Expect: Phone on file 1,837, No phone, email only 419, No phone and no email 47.
SELECT
    c.contact_status,
    COUNT(DISTINCT f.order_id) AS delivered_orders
FROM fp_dw.fct_order_items AS f
INNER JOIN fp_dw.dim_customer AS c
    ON f.customer_key = c.customer_key
WHERE f.order_status = 'delivered'
GROUP BY c.contact_status
ORDER BY delivered_orders DESC;
