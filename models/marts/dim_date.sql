-- One row per day for 2024 and 2025. Orders run from 2024-01-01 to 2025-02-04.
-- The key is the date itself, so the fact can store order_date directly.
SELECT
    calendar_day AS date_key,
    EXTRACT(YEAR FROM calendar_day) AS year,
    EXTRACT(MONTH FROM calendar_day) AS month_number,
    FORMAT_DATE('%B', calendar_day) AS month_name,
    FORMAT_DATE('%Y-%m', calendar_day) AS year_month,
    FORMAT_DATE('%A', calendar_day) AS day_name,
    EXTRACT(DAYOFWEEK FROM calendar_day) IN (1, 7) AS is_weekend
FROM UNNEST(GENERATE_DATE_ARRAY('2024-01-01', '2025-12-31')) AS calendar_day