{% test amount_matches_quantity(model, column_name) %}

-- Returns lines where the amount is not quantity x unit_price, to the cent.
-- Placeholder lines (amount NULL) are skipped.
SELECT
    order_id,
    item_id,
    quantity,
    unit_price,
    {{ column_name }}
FROM {{ model }}
WHERE {{ column_name }} IS NOT NULL
  AND ABS({{ column_name }} - quantity * unit_price) > 0.005

{% endtest %}