{% snapshot snap_customers %}

{{
    config(
        target_schema=target.schema,
        unique_key='customer_id',
        strategy='check',
        check_cols=['loyalty_tier', 'zip', 'city', 'state']
    )
}}

-- fp_customers has no updated_at column, so the timestamp strategy has nothing to read.
-- Check compares the four Type 2 columns on every run and opens a new version when any of
-- them changes. A move changes zip, city and state together, so it makes one version, not three.
-- Only the key and the tracked columns are captured. The Type 1 columns come from staging.
SELECT
    customer_id,
    loyalty_tier,
    zip,
    city,
    state
FROM {{ source('raw', 'fp_customers') }}

{% endsnapshot %}