{% snapshot snap_restaurants %}

{{
    config(
        target_schema=target.schema,
        unique_key='restaurant_id',
        strategy='check',
        check_cols=['commission_rate']
    )
}}

-- Same reason as customers: no updated_at column, so check is the only strategy that fits.
-- Only the rate is tracked. Name, cuisine, location and is_active are Type 1 and come
-- from staging.
SELECT
    restaurant_id,
    commission_rate
FROM {{ source('raw', 'fp_restaurants') }}

{% endsnapshot %}