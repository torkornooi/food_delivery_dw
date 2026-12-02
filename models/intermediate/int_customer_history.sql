-- One row per customer version.
-- Tier and address come from the snapshot (Type 2). Name, contact status and signup date
-- come from staging (Type 1), so a correction reaches every version. A snapshot never
-- updates columns it doesn't check, so Type 1 values can't come from it.
-- The first snapshot ran long after the orders, so each customer's first version is
-- stretched back to 1900-01-01. Otherwise no 2024 order would find a customer.
SELECT
    s.dbt_scd_id,
    s.customer_id,
    c.first_name,
    c.last_name,
    CASE
        WHEN c.phone IS NOT NULL THEN 'Phone on file'
        WHEN c.email IS NOT NULL THEN 'No phone, email only'
        ELSE 'No phone and no email'
    END AS contact_status,
    s.zip AS zip_code,
    s.city,
    s.state,
    s.loyalty_tier,
    c.signup_date,
    IF(
        ROW_NUMBER() OVER (PARTITION BY s.customer_id ORDER BY s.dbt_valid_from) = 1,
        DATE '1900-01-01',
        DATE(s.dbt_valid_from)
    ) AS valid_from,
    COALESCE(DATE(s.dbt_valid_to), DATE '9999-12-31') AS valid_to,
    s.dbt_valid_to IS NULL AS is_current
FROM {{ ref('snap_customers') }} AS s
LEFT JOIN {{ ref('stg_customers') }} AS c
    ON s.customer_id = c.customer_id