# food_delivery_dw

Milestone 3 dbt project. It builds a star schema in the BigQuery dataset fp_dw from the
five raw tables in final_project: one fact table, fct_order_items, and five dimensions.
dim_customer and dim_restaurant are Type 2 and are fed by two snapshots.

Run these in order. The snapshots feed the dimensions, so they go first:

    dbt snapshot
    dbt run
    dbt test