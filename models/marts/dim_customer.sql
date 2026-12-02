-- Type 2 customer dimension: one row per customer version (200 rows until something changes).
-- The raw email and phone stay in fp_customers. Analysts need to know whether we can reach
-- a customer (Milestone 1, Observation 1), not the number itself.
SELECT
    dbt_scd_id AS customer_key,
    customer_id,
    first_name,
    last_name,
    contact_status,
    zip_code,
    city,
    state,
    loyalty_tier,
    signup_date,
    valid_from,
    valid_to,
    is_current
FROM {{ ref('int_customer_history') }}