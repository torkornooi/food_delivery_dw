-- One row per customer (200 rows).
SELECT
    customer_id,
    first_name,
    last_name,
    email,
    phone,
    zip AS zip_code,
    city,
    state,
    loyalty_tier,
    signup_date
FROM {{ source('raw', 'fp_customers') }}