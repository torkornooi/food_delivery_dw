-- Type 2 restaurant dimension: one row per restaurant version (40 rows until a rate changes).
SELECT
    dbt_scd_id AS restaurant_key,
    restaurant_id,
    restaurant_name,
    cuisine,
    zip_code,
    city,
    state,
    is_active,
    commission_rate,
    valid_from,
    valid_to,
    is_current
FROM {{ ref('int_restaurant_history') }}