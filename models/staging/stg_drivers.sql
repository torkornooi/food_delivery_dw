-- One row per driver (30 rows).
SELECT
    driver_id,
    driver_name,
    vehicle_type,
    region,
    hire_date,
    status AS driver_status
FROM {{ source('raw', 'fp_drivers') }}