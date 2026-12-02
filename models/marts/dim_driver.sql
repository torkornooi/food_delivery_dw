-- Type 1 driver dimension: one row per driver (30 rows).
SELECT
    TO_HEX(MD5(CAST(d.driver_id AS STRING))) AS driver_key,
    d.driver_id,
    d.driver_name,
    d.vehicle_type,
    d.region,
    c.main_city,
    d.hire_date,
    d.driver_status
FROM {{ ref('stg_drivers') }} AS d
LEFT JOIN {{ ref('int_driver_cities') }} AS c
    ON d.driver_id = c.driver_id