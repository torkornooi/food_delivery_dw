-- One row per restaurant version.
-- commission_rate comes from the snapshot (Type 2). Everything else comes from staging
-- (Type 1).
-- Restaurants 41 and 42 are left out. They have no menu items and no orders, and they look
-- like retyped copies of restaurants 1 and 2 (Milestone 2, Query 9). The rule is
-- "no menu, no restaurant", so no ids are hardcoded.
-- First versions are stretched back to 1900-01-01, for the same reason as customers.
SELECT
    s.dbt_scd_id,
    s.restaurant_id,
    r.restaurant_name,
    r.cuisine,
    r.zip_code,
    r.city,
    r.state,
    r.is_active,
    CAST(s.commission_rate AS NUMERIC) AS commission_rate,
    IF(
        ROW_NUMBER() OVER (PARTITION BY s.restaurant_id ORDER BY s.dbt_valid_from) = 1,
        DATE '1900-01-01',
        DATE(s.dbt_valid_from)
    ) AS valid_from,
    COALESCE(DATE(s.dbt_valid_to), DATE '9999-12-31') AS valid_to,
    s.dbt_valid_to IS NULL AS is_current
FROM {{ ref('snap_restaurants') }} AS s
LEFT JOIN {{ ref('stg_restaurants') }} AS r
    ON s.restaurant_id = r.restaurant_id
WHERE s.restaurant_id IN (SELECT restaurant_id FROM {{ ref('stg_menu_items') }})