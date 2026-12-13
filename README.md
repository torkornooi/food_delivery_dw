# food_delivery_dw

A dbt project that cleans five raw food delivery tables in BigQuery, builds a star schema from them, and feeds a Power BI dashboard. This is my ALY6600 final project, Milestones 1 to 4.

| Part | Where it lives |
|---|---|
| Raw data | BigQuery dataset `final_project` (5 tables, CSV copies in `data/`) |
| Star schema | BigQuery dataset `fp_dw`, built by dbt |
| dbt project | this repo: 2 snapshots, 15 models, 16 tests |
| Design as DDL | `ddl/star_schema_ddl.sql` (runs in its own dataset, `fp_dw_ddl`) |
| Analysis SQL | `analyses/window_queries.sql`, `analyses/dashboard_checks.sql` |
| Dashboard | `dashboard/delivery_dashboard.pbix` (Power BI, Import mode) and a PDF copy |

## Contents

1. [Project overview](#1-project-overview)
2. [Data sources](#2-data-sources)
3. [Dimensional model](#3-dimensional-model)
4. [SCD decisions](#4-scd-decisions)
5. [dbt pipeline and DAG](#5-dbt-pipeline-and-dag)
6. [Testing strategy](#6-testing-strategy)
7. [Dashboard](#7-dashboard)
8. [Assumptions and limitations](#8-assumptions-and-limitations)
9. [Setup: run it yourself](#9-setup-run-it-yourself)
10. [Repository layout](#10-repository-layout)

## 1. Project overview

**Business process.** Order fulfilment. A customer picks items from one restaurant's menu and checks out. A driver brings the order, and it ends as delivered or cancelled.

**The problem.** The raw orders table stores one row per item and copies the customer, restaurant, tip and status onto every row. Profiling and querying it in Milestones 1 and 2 turned up:

- `order_status` spelled five ways for two statuses
- 23 order/item pairs stored twice
- 62 lines with a quantity of 99, a placeholder that pushes one line to 2,328.48
- the tip, given once per order, repeated on every line of that order
- two restaurants (41 and 42) with no menu and no orders
- 41 customers with no phone number

In Milestone 2 every query had to repeat the same fixes, and one forgotten rule put 79,872.21 of extra sales on 55 lines. This project makes each fix once, in dbt, and serves the result as a star schema a BI tool can read without any cleaning.

**What the dashboard answers.**

1. Is each loyalty tier worth more to us than the tier below it?
2. Who earns the most in tips within each vehicle type?
3. How many deliveries go to customers we can't phone?

**How the milestones connect.** M1 profiled the data and normalized it to 3NF. M2 wrote analytical queries and compared the flat and normalized schemas. M3 designed the star schema and built it with dbt. M4 (this release) adds the dashboard and this README.

## 2. Data sources

Five tables in the BigQuery dataset `final_project`. Orders run from 2024-01-01 to 2025-02-04.

| Raw table | Rows | One row is | Feeds |
|---|---|---|---|
| `fp_orders` | 5,011 | one item on one order, as stored | `fct_order_items` |
| `fp_customers` | 200 | one customer | `dim_customer` (through `snap_customers`) |
| `fp_restaurants` | 42 | one restaurant | `dim_restaurant` (through `snap_restaurants`) |
| `fp_menu_items` | 214 | one menu item | `dim_item` |
| `fp_drivers` | 30 | one driver | `dim_driver` |

Where each known problem is fixed:

| Problem | Fix | Model |
|---|---|---|
| Mixed casing in status and payment method | `LOWER()` | `stg_orders` |
| 23 repeated order/item pairs | keep the lower quantity, line_total and discount | `int_order_items` |
| Quantity 99 placeholder (62 raw lines, 61 after the pair rule) | quantity and sales_value become NULL, the line stays | `int_order_items` |
| Tip repeated on every line | split evenly across the order's lines | `int_order_items` |
| Restaurants 41 and 42 | left out by the rule "no menu, no restaurant" | `int_restaurant_history` |
| The Round Rock line (customer 5 in the wrong city) | dimensions load from the master tables, not the copies in `fp_orders` | all dimensions |
| Missing phone numbers | one flag, `contact_status` | `int_customer_history` |

## 3. Dimensional model

**Grain.** One row in `fct_order_items` is one menu item on one customer order (4,988 rows).

```mermaid
erDiagram
    dim_date ||--o{ fct_order_items : "order_date_key"
    dim_customer ||--o{ fct_order_items : "customer_key"
    dim_restaurant ||--o{ fct_order_items : "restaurant_key"
    dim_item ||--o{ fct_order_items : "item_key"
    dim_driver ||--o{ fct_order_items : "driver_key"

    fct_order_items {
        string order_item_key PK
        date order_date_key FK
        string customer_key FK
        string restaurant_key FK
        string item_key FK
        string driver_key FK
        int order_id "degenerate"
        string order_status "degenerate"
        string payment_method "degenerate"
        int quantity
        numeric sales_value
        numeric discount
        numeric commission_earned
        numeric tip_share
    }
    dim_customer {
        string customer_key PK
        int customer_id
        string first_name
        string last_name
        string contact_status
        string zip_code "Type 2"
        string city "Type 2"
        string state "Type 2"
        string loyalty_tier "Type 2"
        date signup_date
        date valid_from
        date valid_to
        bool is_current
    }
    dim_restaurant {
        string restaurant_key PK
        int restaurant_id
        string restaurant_name
        string cuisine
        string zip_code
        string city
        string state
        bool is_active
        numeric commission_rate "Type 2"
        date valid_from
        date valid_to
        bool is_current
    }
    dim_item {
        string item_key PK
        int item_id
        string item_name
        string item_category
        numeric base_price
        string restaurant_name
        string cuisine
    }
    dim_driver {
        string driver_key PK
        int driver_id
        string driver_name
        string vehicle_type
        string region
        string main_city
        date hire_date
        string driver_status
    }
    dim_date {
        date date_key PK
        int year
        int month_number
        string month_name
        string year_month
        string day_name
        bool is_weekend
    }
```

**Facts**

| Column | Additivity | Note |
|---|---|---|
| `quantity` | additive | NULL on the 61 placeholder lines |
| `sales_value` | additive | delivered sales add up to 87,164.99 |
| `discount` | additive if it is money | stored per line, because 1,322 orders carry different discounts on different lines |
| `commission_earned` | additive | `sales_value` × the rate valid on the order date |
| `tip_share` | additive over whole orders | exact for any group of whole orders (driver, payment method, day); by item it is an estimate |

**Dimensions**

| Dimension | Rows | Key | Gives |
|---|---|---|---|
| `dim_customer` | 200, one per version | `dbt_scd_id` (MD5) | who ordered, where they lived and their tier at the time |
| `dim_restaurant` | 40, one per version | `dbt_scd_id` (MD5) | who cooked it and the commission rate on the order date |
| `dim_item` | 214 | MD5 of `item_id` | what was ordered |
| `dim_driver` | 30 | MD5 of `driver_id` | who delivered it, on what vehicle, in which city |
| `dim_date` | 731 | the date itself | when it was ordered |

Two rules for anyone querying the star:

- Count orders with `COUNT(DISTINCT order_id)`. An order has several lines, so adding rows overcounts.
- Sales and commission questions filter on `order_status = 'delivered'`. Cancelled orders keep their values so lost sales can still be measured.

## 4. SCD decisions

| Dimension | Type 2 (history kept) | Type 1 (overwritten) | Type 0 (never changes) | Why |
|---|---|---|---|---|
| `dim_customer` | `loyalty_tier`, `zip_code`, `city`, `state` | `first_name`, `last_name`, `contact_status` | `customer_id`, `signup_date` | Tier and state reports must count each order under the tier and state the customer had when ordering. Names and the contact flag only matter as they are today. |
| `dim_restaurant` | `commission_rate` | name, cuisine, location, `is_active` | `restaurant_id` | Commission already earned has to stay at the rate on the order date. |
| `dim_item` | none | name, category, `base_price`, restaurant name, cuisine | `item_id` | Category sales should follow today's menu. The price actually paid is already on the fact. |
| `dim_driver` | none | name, `vehicle_type`, `region`, `main_city`, `driver_status` | `driver_id`, `hire_date` | The source keeps no history. `vehicle_type` is the next column I would snapshot. |
| `dim_date` | none | none | all | The calendar doesn't change. |

**How Type 2 works here.** Neither source table has an `updated_at` column, so both snapshots use the `check` strategy. `int_customer_history` and `int_restaurant_history` turn `dbt_valid_from` and `dbt_valid_to` into `valid_from`, `valid_to` and `is_current`. A version applies from `valid_from` up to the day before `valid_to`, so versions never overlap. The current version has `valid_to = 9999-12-31`. The fact picks a version with `order_date >= valid_from AND order_date < valid_to`.

**The first version starts on 1900-01-01.** The first snapshot ran in 2026, after every order. A version starting that day would match no order, so I stretched each first version back. That assumes nobody changed tier, address or rate during 2024 (see section 8).

**Tested example.** I upgraded Jack Stone (customer 47) from Silver to Gold in the source and ran `dbt snapshot` and `dbt run` again. His Silver row closed on 2026-12-02 and a Gold row opened. All 17 of his deliveries still point to the Silver key, so tier reports didn't move. The upgrade is still in my source table, which is why my `dim_customer` has 201 rows instead of 200.

## 5. dbt pipeline and DAG

Run order. The snapshots go first because two dimensions read them:

```bash
dbt snapshot
dbt run
dbt test
```

| Layer | Models | Built as | Job |
|---|---|---|---|
| Snapshots | `snap_customers`, `snap_restaurants` | snapshot tables | Type 2 history of the tracked columns |
| Staging | `stg_customers`, `stg_drivers`, `stg_menu_items`, `stg_orders`, `stg_restaurants` | views | one per source table: rename, cast money to NUMERIC, lowercase status and payment method. Nothing is removed. |
| Intermediate | `int_order_items`, `int_customer_history`, `int_restaurant_history`, `int_driver_cities` | views | the business rules: pair rule, 99 rule, tip split, versions, each driver's main city |
| Marts | `dim_customer`, `dim_restaurant`, `dim_item`, `dim_driver`, `dim_date`, `fct_order_items` | tables | keys and joins only |

```mermaid
flowchart LR
    subgraph raw [final_project]
        c[fp_customers]
        r[fp_restaurants]
        m[fp_menu_items]
        d[fp_drivers]
        o[fp_orders]
    end
    c --> snc[snap_customers]
    r --> snr[snap_restaurants]
    c --> sc[stg_customers]
    r --> sr[stg_restaurants]
    m --> sm[stg_menu_items]
    d --> sd[stg_drivers]
    o --> so[stg_orders]
    snc --> ich[int_customer_history]
    sc --> ich
    snr --> irh[int_restaurant_history]
    sr --> irh
    sm --> irh
    so --> ioi[int_order_items]
    so --> idc[int_driver_cities]
    sr --> idc
    ich --> dc[dim_customer]
    irh --> dr[dim_restaurant]
    sm --> di[dim_item]
    sr --> di
    sd --> dd[dim_driver]
    idc --> dd
    dt[dim_date]
    ioi --> f[fct_order_items]
    dc --> f
    dr --> f
    di --> f
    dd --> f
    f --> bi[Power BI dashboard]
    dc --> bi
    dr --> bi
    di --> bi
    dd --> bi
    dt --> bi
```

`dim_date` is generated from a date range and has no parents. The Power BI node is not a dbt model. It shows where the marts go.

![dbt lineage graph from dbt docs](images/lineage.png)
<!-- Screenshot: dbt docs lineage graph (the full DAG). Save it as images/lineage.png -->

## 6. Testing strategy

Each test sits where my data has already gone wrong, or where one of my own rules could break. There are 16: 6 `unique`, 2 `not_null`, 4 `accepted_values`, 2 `relationships` and 2 custom.

| # | Test | Column | Fails when |
|---|---|---|---|
| 1 | unique | `stg_customers.customer_id` | a customer would get two current versions |
| 2 | unique | `stg_restaurants.restaurant_id` | a restaurant would get two current rates |
| 3 | accepted_values | `stg_orders.order_status` | a new spelling slips past the `'delivered'` filter |
| 4 | accepted_values | `stg_orders.payment_method` | a new spelling splits one payment method in two |
| 5 | `amount_matches_quantity` (custom) | `int_order_items.sales_value` | the pair rule mixes one row's quantity with the other row's total |
| 6 | unique | `dim_customer.customer_key` | one line matches two versions |
| 7 | unique, where `is_current` | `dim_customer.customer_id` | two versions of a customer are open at once |
| 8 | accepted_values | `dim_customer.loyalty_tier` | a misspelled tier opens a fake fourth tier |
| 9 | unique | `dim_restaurant.restaurant_key` | one line matches two commission rates |
| 10 | accepted_values | `dim_restaurant.cuisine` | restaurant 42's `'sushi'` comes back and splits Sushi |
| 11 | unique | `fct_order_items.order_item_key` | the pair rule broke and lines count twice |
| 12 | not_null | `fct_order_items.customer_key` | an order fell outside every customer version |
| 13 | relationships | `fct_order_items.customer_key` | a key points to a version that doesn't exist |
| 14 | not_null | `fct_order_items.restaurant_key` | an order has no rate, so its commission drops out |
| 15 | relationships | `fct_order_items.restaurant_key` | a key points to a version that doesn't exist |
| 16 | `tip_shares_add_up` (custom) | `fct_order_items.tip_share` | an order's shares stop adding up to its tip |

The two custom tests are in `tests/generic/`. Each test's reason is written next to it in `staging.yml`, `intermediate.yml` and `marts.yml`.

**Checking the dashboard.** `analyses/dashboard_checks.sql` rebuilds every number on the dashboard in plain SQL. If Power BI and the SQL disagree, the DAX is wrong, not the star.

![dbt test result, PASS=16](images/dbt_test.png)
<!-- Screenshot: the dbt test run showing PASS=16. Save it as images/dbt_test.png -->

## 7. Dashboard

**File.** `dashboard/delivery_dashboard.pbix`, with a PDF copy next to it. It is one page.

**Connection.** Power BI Desktop, Google BigQuery connector, **Import** mode. It loads the six tables of `fp_dw` and nothing from `final_project`. I chose Import because the star only changes when dbt runs, so a live connection would buy nothing. The file also opens with its data even for someone without access to my BigQuery project.

**Model.** Five many-to-one relationships from the dimensions to `fct_order_items`, single direction: `order_date_key` to `dim_date[date_key]`, and each `*_key` to the same column in its dimension.

![Power BI model view](images/model_view.png)
<!-- Screenshot: Power BI Model view showing the star. Save it as images/model_view.png -->

**Measures (DAX)**

```dax
Delivered Sales = CALCULATE ( SUM ( fct_order_items[sales_value] ), fct_order_items[order_status] = "delivered" )
Delivered Orders = CALCULATE ( DISTINCTCOUNT ( fct_order_items[order_id] ), fct_order_items[order_status] = "delivered" )
Commission Earned = CALCULATE ( SUM ( fct_order_items[commission_earned] ), fct_order_items[order_status] = "delivered" )
Tips = CALCULATE ( SUM ( fct_order_items[tip_share] ), fct_order_items[order_status] = "delivered" )
Customers = CALCULATE ( DISTINCTCOUNT ( dim_customer[customer_id] ), fct_order_items[order_status] = "delivered", CROSSFILTER ( fct_order_items[customer_key], dim_customer[customer_key], BOTH ) )
Commission per Customer = DIVIDE ( [Commission Earned], [Customers] )
Platform Average = CALCULATE ( [Commission per Customer], REMOVEFILTERS ( dim_customer[loyalty_tier], dim_customer[tier_order] ) )
```

`Customers` counts people, not versions, and only those with a delivered order in the current filter. `Platform Average` divides all commission by all customers, so it is not an average of the three tier averages. `tier_order` is a calculated column (Bronze 1, Silver 2, Gold 3) used only to sort the tier axis.

**Views**

| Business question | Visual | Answer (all cities) |
|---|---|---|
| KPI cards | four cards | 87,164.99 delivered sales, 2,303 delivered orders, 13,705.84 commission, 5,803.00 tips |
| Is each loyalty tier worth more to us than the tier below it? | column chart of `Commission per Customer` by tier, with a constant line at `Platform Average` | No. Silver 71.14, Gold 67.11, Bronze 67.02. Gold is below the platform average of 68.53. |
| Who earns the most in tips within each vehicle type? | bar chart of `Tips` by driver, coloured by `vehicle_type`, top 10 | Nora Rossi on a scooter (402.00), Cole Patel on a bike (401.50), Ella Reed in a car (348.50) |
| How many deliveries go to customers we can't phone? | bar chart of `Delivered Orders` by `contact_status` | 466 of 2,303 (20%): 419 with an email only, 47 with no contact at all |

**Filters.** Two slicers built on dimension attributes: `dim_restaurant[city]` (dropdown) and `dim_driver[vehicle_type]` (buttons). Both filter every visual on the page.

**What a stakeholder can act on.** The Gold tier isn't paying for itself, so its perks need a cost check. Bigger vehicles don't earn bigger tips, so tips are no reason to favour cars when hiring. One delivery in five goes to a customer we can't phone, so the phone field should be required at checkout.

**Refreshing.** After a new `dbt run`, open the file and click **Home > Refresh**.

![Dashboard](dashboard/dashboard.png)
<!-- Screenshot: the full dashboard page with no slicer selected. Save it as dashboard/dashboard.png -->

## 8. Assumptions and limitations

- **The pair rule is a guess.** For the 23 repeated pairs I keep the lower row, because it never overstates sales. If both rows of each pair are real, my rule leaves out 433.98 of delivered sales.
- **99 means "unknown".** I treat a quantity of 99 as a placeholder. Those 61 lines stay in the fact with NULL sales.
- **The tip split is even.** A tip pays for the delivery, not the food. Tips by driver, payment method or day are exact. Tips by item or category are an estimate.
- **A blank tip means "not recorded".** It stays NULL, not 0, so averages skip it.
- **Discount is assumed to be money.** The data never says whether it is a dollar amount or a percent.
- **History starts in 2026.** Every Type 2 version opened when the snapshots first ran and was stretched back to 1900-01-01. The 2024 numbers assume no tier, address or rate changed that year.
- **`vehicle_type` is Type 1.** If a driver switches vehicle, their old tips move to the new vehicle group.
- **`main_city` is worked out.** It is the city a driver delivers in most, recalculated on every run, not a stored fact.
- **Restaurants 41 and 42 are out.** They look like retyped copies of restaurants 1 and 2 and have no menu.
- **Jack Stone is Gold now.** My Type 2 test changed the source table. On a fresh load he is Silver and `dim_customer` has 200 rows.
- **The dashboard is a snapshot.** Import mode shows the data as of the last refresh, and the star is only as current as the last `dbt run`.
- **February 2025 is partial.** The data stops on 2025-02-04.

## 9. Setup: run it yourself

You need a Google account with a Google Cloud project (the free BigQuery sandbox is enough), a dbt Cloud account (the free Developer plan is enough; dbt Cloud is now called the dbt platform), and Power BI Desktop on Windows if you want to open the dashboard.

**Step 1. Get the code.**

```bash
git clone https://github.com/torkornooi/food_delivery_dw.git
cd food_delivery_dw
```

**Step 2. Load the raw data.** Open Cloud Shell from the Google Cloud console (the `>_` button at the top right), clone the repo there as in step 1, and run the commands below. They create `final_project` and load the five CSVs from `data/`. The schema is written out because auto-detect would turn `zip` into a number and drop the leading zero of Boston's 02108.

```bash
bq --location=US mk --dataset final_project

bq load --source_format=CSV --skip_leading_rows=1 final_project.fp_customers data/fp_customers.csv \
  customer_id:INTEGER,first_name:STRING,last_name:STRING,email:STRING,phone:STRING,zip:STRING,city:STRING,state:STRING,loyalty_tier:STRING,signup_date:DATE

bq load --source_format=CSV --skip_leading_rows=1 final_project.fp_drivers data/fp_drivers.csv \
  driver_id:INTEGER,driver_name:STRING,vehicle_type:STRING,region:STRING,hire_date:DATE,status:STRING

bq load --source_format=CSV --skip_leading_rows=1 final_project.fp_menu_items data/fp_menu_items.csv \
  item_id:INTEGER,restaurant_id:INTEGER,item_name:STRING,item_category:STRING,base_price:FLOAT

bq load --source_format=CSV --skip_leading_rows=1 final_project.fp_restaurants data/fp_restaurants.csv \
  restaurant_id:INTEGER,restaurant_name:STRING,cuisine:STRING,zip:STRING,city:STRING,state:STRING,commission_rate:FLOAT,is_active:INTEGER

bq load --source_format=CSV --skip_leading_rows=1 final_project.fp_orders data/fp_orders.csv \
  order_id:INTEGER,order_datetime:DATETIME,customer_id:INTEGER,customer_name:STRING,customer_email:STRING,customer_city:STRING,customer_zip:STRING,customer_state:STRING,restaurant_id:INTEGER,restaurant_name:STRING,restaurant_cuisine:STRING,driver_id:INTEGER,item_id:INTEGER,item_name:STRING,item_category:STRING,unit_price:FLOAT,quantity:INTEGER,line_total:FLOAT,discount:FLOAT,tip:FLOAT,payment_method:STRING,order_status:STRING
```

**Step 3. Connect dbt Cloud.**

1. In Google Cloud, create a service account with the roles **BigQuery Data Editor** and **BigQuery Job User**, and download a JSON key for it.
2. Fork this repo to your own GitHub account.
3. In dbt Cloud, create a project. Choose **BigQuery** as the connection, upload the JSON key and set the location to `US`.
4. Under development credentials, set the dataset to `fp_dw`.
5. Connect GitHub and pick your fork as the repository.
6. Open the IDE (Studio IDE).

**Step 4. Build and test.** In the dbt Cloud command bar:

```bash
dbt snapshot
dbt run
dbt test
dbt docs generate
```

`dbt test` should end with PASS=16. Open the docs to see the lineage graph.

*dbt Core instead of dbt Cloud:* run `pip install dbt-bigquery`, add the profile below to `~/.dbt/profiles.yml`, run `gcloud auth application-default login` (not needed in Cloud Shell), then run step 4 from the repo folder.

```yaml
food_delivery_dw:
  target: dev
  outputs:
    dev:
      type: bigquery
      method: oauth
      project: YOUR_PROJECT_ID
      dataset: fp_dw
      location: US
      threads: 4
```

**Step 5. Check the row counts.** Expect 4,988, 200, 40, 214, 30 and 731.

```sql
SELECT 'fct_order_items' AS table_name, COUNT(*) AS row_count FROM fp_dw.fct_order_items
UNION ALL SELECT 'dim_customer', COUNT(*) FROM fp_dw.dim_customer
UNION ALL SELECT 'dim_restaurant', COUNT(*) FROM fp_dw.dim_restaurant
UNION ALL SELECT 'dim_item', COUNT(*) FROM fp_dw.dim_item
UNION ALL SELECT 'dim_driver', COUNT(*) FROM fp_dw.dim_driver
UNION ALL SELECT 'dim_date', COUNT(*) FROM fp_dw.dim_date;
```

**Step 6 (optional). Replay the Type 2 test.**

```sql
UPDATE final_project.fp_customers SET loyalty_tier = 'Gold' WHERE customer_id = 47;
```

Then run `dbt snapshot` and `dbt run` again, and query `fp_dw.dim_customer WHERE customer_id = 47`. You should see a closed Silver row and a current Gold row. This changes your source table for good, so do it in a test project.

**Step 7. Open the dashboard.** Open `dashboard/delivery_dashboard.pbix`. The data is saved inside, so it works straight away. To point it at your own project: **Home > Transform data**, select a query, open **Advanced Editor**, replace my project ID with yours, repeat for all six queries, then **Close & Apply** and **Refresh**.

## 10. Repository layout

```text
food_delivery_dw/
├── README.md
├── dbt_project.yml
├── data/                      raw CSVs for setup step 2
├── models/
│   ├── staging/               5 views + staging.yml (sources, 4 tests)
│   ├── intermediate/          4 views + intermediate.yml (1 test)
│   └── marts/                 6 tables + marts.yml (11 tests)
├── snapshots/                 snap_customers, snap_restaurants
├── tests/generic/             amount_matches_quantity, tip_shares_add_up
├── analyses/                  window_queries.sql, dashboard_checks.sql
├── ddl/                       star_schema_ddl.sql
├── dashboard/                 delivery_dashboard.pbix, delivery_dashboard.pdf, dashboard.png
└── images/                    lineage.png, dbt_test.png, model_view.png
```
