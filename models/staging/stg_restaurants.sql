-- One row per restaurant (42 rows).
-- Restaurant 42's cuisine ('sushi') is left as it is. Restaurant 42 is dropped in
-- int_restaurant_history, and the cuisine test on dim_restaurant would catch it if it came back.
SELECT
    restaurant_id,
    TRIM(restaurant_name) AS restaurant_name,
    cuisine,
    zip AS zip_code,
    city,
    state,
    CAST(commission_rate AS NUMERIC) AS commission_rate,
    is_active = 1 AS is_active
FROM {{ source('raw', 'fp_restaurants') }}