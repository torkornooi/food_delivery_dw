{% test tip_shares_add_up(model, column_name) %}

-- Returns orders whose tip shares on the fact don't add back up to the recorded tip.
-- An order missing from the fact also fails, because its shares come back NULL.
-- Orders with no recorded tip are skipped, since their shares are NULL on purpose.
WITH fact_tips AS (
    SELECT
        order_id,
        SUM({{ column_name }}) AS shared_tip
    FROM {{ model }}
    GROUP BY order_id
),

source_tips AS (
    SELECT
        order_id,
        MAX(tip) AS tip
    FROM {{ ref('stg_orders') }}
    GROUP BY order_id
)

SELECT
    s.order_id,
    s.tip,
    f.shared_tip
FROM source_tips AS s
LEFT JOIN fact_tips AS f
    ON s.order_id = f.order_id
WHERE s.tip IS NOT NULL
  AND (f.shared_tip IS NULL OR ABS(f.shared_tip - s.tip) > 0.01)

{% endtest %}