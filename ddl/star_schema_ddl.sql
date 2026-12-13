-- Final Project, Milestone 3: star schema DDL
-- This is my design written as DDL. dbt builds the same tables in fp_dw, so I run this file in its own dataset, fp_dw_ddl, where nothing can clash. Dimensions come first, because the fact table points to them.

-- BigQuery doesn't enforce keys, so every key is declared NOT ENFORCED and the dbt tests do the real checking. The 1900-01-01, 9999-12-31 and TRUE values in the SCD columns are set by dbt when rows load (int_customer_history and int_restaurant_history), not here.

-- To i want to run this again, i would drop the dataset first using this line: DROP SCHEMA fp_dw_ddl CASCADE;
CREATE SCHEMA IF NOT EXISTS fp_dw_ddl;

-- One row per day in 2024 and 2025. The date itself is the key.
CREATE TABLE fp_dw_ddl.dim_date (
    date_key      DATE    NOT NULL,  -- natural key used as the key
    year          INT64   NOT NULL,
    month_number  INT64   NOT NULL,
    month_name    STRING  NOT NULL,
    year_month    STRING  NOT NULL,  -- '2024-08'
    day_name      STRING  NOT NULL,
    is_weekend    BOOL    NOT NULL,
    PRIMARY KEY (date_key) NOT ENFORCED
);

-- Type 2 on loyalty_tier, zip_code, city and state. One row per customer version.
CREATE TABLE fp_dw_ddl.dim_customer (
    customer_key    STRING  NOT NULL,  -- surrogate key: MD5 hash (dbt_scd_id), one per version
    customer_id     INT64   NOT NULL,  -- natural key, repeats across versions
    first_name      STRING  NOT NULL,
    last_name       STRING  NOT NULL,
    contact_status  STRING  NOT NULL,  -- 'Phone on file', 'No phone, email only', 'No phone and no email'
    zip_code        STRING  NOT NULL,  -- Type 2
    city            STRING  NOT NULL,  -- Type 2
    state           STRING  NOT NULL,  -- Type 2
    loyalty_tier    STRING  NOT NULL,  -- Type 2
    signup_date     DATE    NOT NULL,
    valid_from      DATE    NOT NULL,  -- first day this version applies
    valid_to        DATE    NOT NULL,  -- first day it stops applying, 9999-12-31 while current
    is_current      BOOL    NOT NULL,
    PRIMARY KEY (customer_key) NOT ENFORCED
);

-- Type 2 on commission_rate. One row per restaurant version (40 restaurants;
-- 41 and 42 have no menu and are left out).
CREATE TABLE fp_dw_ddl.dim_restaurant (
    restaurant_key   STRING   NOT NULL,  -- surrogate key: MD5 hash (dbt_scd_id), one per version
    restaurant_id    INT64    NOT NULL,  -- natural key, repeats across versions
    restaurant_name  STRING   NOT NULL,
    cuisine          STRING   NOT NULL,
    zip_code         STRING   NOT NULL,
    city             STRING   NOT NULL,
    state            STRING   NOT NULL,
    is_active        BOOL     NOT NULL,
    commission_rate  NUMERIC  NOT NULL,  -- Type 2
    valid_from       DATE     NOT NULL,
    valid_to         DATE     NOT NULL,
    is_current       BOOL     NOT NULL,
    PRIMARY KEY (restaurant_key) NOT ENFORCED
);

-- Type 1. One row per menu item (214 rows).
CREATE TABLE fp_dw_ddl.dim_item (
    item_key         STRING   NOT NULL,  -- surrogate key: MD5 of item_id
    item_id          INT64    NOT NULL,  -- natural key
    item_name        STRING   NOT NULL,
    item_category    STRING   NOT NULL,
    base_price       NUMERIC  NOT NULL,
    restaurant_name  STRING   NOT NULL,
    cuisine          STRING   NOT NULL,
    PRIMARY KEY (item_key) NOT ENFORCED
);

-- Type 1. One row per driver (30 rows).
CREATE TABLE fp_dw_ddl.dim_driver (
    driver_key     STRING  NOT NULL,  -- surrogate key: MD5 of driver_id
    driver_id      INT64   NOT NULL,  -- natural key
    driver_name    STRING  NOT NULL,
    vehicle_type   STRING  NOT NULL,
    region         STRING  NOT NULL,
    main_city      STRING,            -- worked out from the orders; NULL for a driver with none yet
    hire_date      DATE    NOT NULL,
    driver_status  STRING  NOT NULL,
    PRIMARY KEY (driver_key) NOT ENFORCED
);

-- Grain: one menu item on one customer order (4,988 rows).
CREATE TABLE fp_dw_ddl.fct_order_items (
    order_item_key     STRING   NOT NULL,  -- MD5 of order_id and item_id
    order_date_key     DATE     NOT NULL,
    customer_key       STRING   NOT NULL,
    restaurant_key     STRING   NOT NULL,
    item_key           STRING   NOT NULL,
    driver_key         STRING   NOT NULL,
    order_id           INT64    NOT NULL,  -- degenerate dimension
    order_status       STRING   NOT NULL,  -- degenerate dimension
    payment_method     STRING   NOT NULL,  -- degenerate dimension
    quantity           INT64,              -- NULL where the source said 99
    sales_value        NUMERIC,            -- NULL where quantity is NULL
    discount           NUMERIC,            -- NULL when nothing was recorded
    commission_earned  NUMERIC,            -- sales_value x the rate valid on the order date
    tip_share          NUMERIC,            -- the order's tip split evenly across its lines; NULL if none recorded
    PRIMARY KEY (order_item_key) NOT ENFORCED,
    FOREIGN KEY (order_date_key) REFERENCES fp_dw_ddl.dim_date(date_key) NOT ENFORCED,
    FOREIGN KEY (customer_key) REFERENCES fp_dw_ddl.dim_customer(customer_key) NOT ENFORCED,
    FOREIGN KEY (restaurant_key) REFERENCES fp_dw_ddl.dim_restaurant(restaurant_key) NOT ENFORCED,
    FOREIGN KEY (item_key) REFERENCES fp_dw_ddl.dim_item(item_key) NOT ENFORCED,
    FOREIGN KEY (driver_key) REFERENCES fp_dw_ddl.dim_driver(driver_key) NOT ENFORCED
);