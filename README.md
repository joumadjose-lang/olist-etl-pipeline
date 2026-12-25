# Olist e-commerce: ETL pipeline, data warehouse and Power BI dashboard

## 1. Business problem

Olist is a Brazilian marketplace that connects small sellers to large online stores. Its order data is spread over separate CSV exports (orders, customers, items, products, sellers, payments, reviews), so sales, delivery performance and customer satisfaction cannot be followed in one place. This project builds a pipeline that turns those raw files into a data warehouse and a dashboard that answers three questions: how much is sold (by period, category and region), how well orders are delivered, and how delivery affects customer reviews. With one view of the data, the company can decide where to act: which products and regions drive its sales, which late deliveries hurt customer ratings, and when to prepare for sales peaks.

## 2. Data

- **Source:** [Brazilian E-Commerce Public Dataset by Olist](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce) (Kaggle, CC BY-NC-SA 4.0).
- **Scope:** about 100,000 orders placed between September 2016 and August 2018.
- **Files used:** 8 of the dataset's CSV files (orders, customers, order items, products, sellers, payments, reviews, category translation).

The CSV files are not stored in this repository. To run the project, download them from Kaggle and put them in a `data/` folder.

## 3. Pipeline

```
CSV files ──► pandas (extract, clean) ──► PostgreSQL "staging" ──► SQL ──► PostgreSQL "dwh" (star schema) ──► Excel export ──► Power BI
```

1. **Extract:** the notebook read the 8 CSV files with pandas.
2. **Transform:** it kept only delivered orders, converted the date columns, standardised city and state names, filled missing product categories with "unknown", added the English category names, aggregated payments to one row per order, and kept one review per order (the most recent answer: 551 reviews were extra reviews of an order already reviewed).
3. **Load:** it loaded the cleaned tables into a PostgreSQL `staging` schema.
4. **Model:** `sql/build_dwh.sql` built the `dwh` star schema from staging.
5. **Export:** the notebook wrote the `dwh` tables to `data/Olist_DWH.xlsx`, one sheet per table.
6. **Visualise:** Power BI loaded that file and showed the tables in a dashboard.

## 4. Data warehouse (star schema)

| Table | Rows | Content |
|---|---|---|
| `fact_orders` | 110,197 | One row per order item: price, freight, payment, delivery days, promised days, late flag, review score, and keys to the dimensions |
| `dim_customer` | 99,441 | Customer city and state |
| `dim_product` | 32,951 | Product category (Portuguese and English) |
| `dim_seller` | 3,095 | Seller city and state |
| `dim_date` | 612 | Purchase date, with year, quarter, month and weekday |

## 5. Dashboard

![Olist e-commerce performance dashboard](images/dashboard.png)

The dashboard was built in the Power BI service. The service can't read a PostgreSQL database running on a personal computer without a gateway, so the `dwh` tables were exported to an Excel file stored on OneDrive and loaded from there. The layout follows common dashboard design practice: a title band, the key figures in one row of cards at the top, then the charts. The whole page uses one light theme in the colours of the Brazilian flag (blue title band, green for the data, yellow for late orders).

- **KPI cards, each with a monthly trend line:** revenue, orders, average delivery days, on-time delivery rate, average review score, freight as a share of item price.
- **Map:** orders by customer state.
- **Line chart:** monthly revenue.
- **Bar charts:** revenue by product category; average review score for on-time vs late orders.
- **Filter:** year (2016, 2017, 2018).

Each chart title states what the chart shows (for example "Late orders score 2.27 stars vs 4.29 on time").

Main measures (DAX):

```
Total Revenue      = SUM(fact_orders[price])
Total Orders       = DISTINCTCOUNT(fact_orders[order_key])
Avg Delivery Days  = AVERAGEX(VALUES(fact_orders[order_key]), CALCULATE(MAX(fact_orders[delivery_days])))
On-time Delivery % = 1 - average of the late flag over orders that have a delivery date
Avg Review Score   = AVERAGEX(VALUES(fact_orders[order_key]), CALCULATE(MAX(fact_orders[review_score])))
Freight % of Price = DIVIDE(SUM(fact_orders[freight_value]), SUM(fact_orders[price]))
```

Delivery and review fields are stored once per order but repeated on each of its items, so the delivery and review measures first take one value per order, then average them.

`order_key` is a numeric code of `order_id` (one code per order). With the two-letter state codes alone (SP, RJ, PA…), the map placed some states outside Brazil, so the map uses a column with the full state name followed by "Brazil" (`state_location` in `dim_customer`).

Each measure was checked against the same calculation in SQL on the PostgreSQL warehouse (same totals, same on-time and late review scores).

Data model in Power BI (one fact table linked to four dimensions):

![Power BI data model](images/data_model.png)

## 6. Results

| Indicator | Value |
|---|---|
| Delivered orders | 96,478 |
| Revenue (item prices, excluding freight) | 13.22 M R$ |
| Average order value | 137.04 R$ |
| Freight | 2.20 M R$ (16.6 % of item prices) |
| Average delivery time | 12.6 days (23.7 days promised on average) |
| Orders delivered on time | 93.2 % (6,534 late orders) |
| Average review score | 4.16 / 5 |

- The top 5 categories by revenue were health & beauty (9.3 %), watches & gifts (8.8 %), bed, bath & table (7.7 %), sports & leisure (7.2 %) and computer accessories (6.7 %).

### Key insights

- **Delivery and reviews:** late orders scored 2.27 stars on average, against 4.29 for orders on time. Late delivery goes with lower ratings.
- **Delivery time:** orders arrived in 12.6 days on average, about 11 days before the promised date of 23.7 days. Most customers got their order early.
- **Revenue trend:** monthly revenue grew about 9 times during 2017 and stayed stable in 2018, between 0.83 M and 0.98 M R$ a month.
- **Regions:** São Paulo, Rio de Janeiro and Minas Gerais placed two thirds of all orders. Sales are concentrated in these three states.
- **Freight:** shipping costs were equal to 16.6 % of the item price, about 16.60 R$ for every 100 R$ of products.

## 7. Recommendations

1. **Delivery and reviews:** track on-time delivery as a key figure, because late orders scored 2.27 stars against 4.29 for orders on time.
2. **Delivery time:** test shorter promised delivery dates, because orders arrived in 12.6 days against 23.7 promised. Test before changing, because a shorter promise could make some orders late.
3. **Revenue trend:** check what changed between 2017 and 2018 once a full year of 2018 data is available, because revenue grew about 9 times in 2017 and stayed stable in 2018 (the dataset stops in August 2018).
4. **Regions:** São Paulo, Rio de Janeiro and Minas Gerais place two thirds of all orders. Prioritise the marketing budget and promotions in these three states, where demand is already proven, while keeping campaigns running in every other state.
5. **Freight:** compare shipping costs across regions and product categories, because on average they equal 16.6 % of the item price.

## 8. Limits

- Revenue is the sum of item prices; freight is counted separately.
- Only delivered orders were kept, so cancelled or unfinished orders don't appear.
- The data stops in August 2018, so 2018 covers only 8 months and can't be compared with 2017 as a full year.
- An order counts as late when it was delivered after the date promised to the customer; 8 delivered orders have no delivery date and are left out of the delivery measures.
- The link between late delivery and low reviews is a correlation; the data alone doesn't prove that the delay caused the low score.

## 9. How to run it

1. Install PostgreSQL and create a database named `final_project` (user `postgres`, password `postgres`, or change them in the notebook).
2. Download the Kaggle CSV files into `data/`.
3. Install the Python packages: `pip install -r requirements.txt`.
4. Run `notebook.ipynb` from top to bottom. It ends by writing `data/Olist_DWH.xlsx`.
5. Open `powerbi/olist_dashboard.pbix` in Power BI Desktop to explore the dashboard.

## 10. Repository contents

| File | Content |
|---|---|
| `notebook.ipynb` | Extract, clean, load into staging, build the star schema, check the results, export to Excel |
| `sql/build_dwh.sql` | SQL that builds the `dwh` star schema |
| `images/dashboard.png` | Screenshot of the Power BI dashboard |
| `images/data_model.png` | Screenshot of the Power BI data model |
| `powerbi/olist_dashboard.pbix` | Power BI dashboard |
| `requirements.txt` | Python packages |

**Tools:** Python (pandas, SQLAlchemy), PostgreSQL, SQL, Excel, Power BI (DAX, Power Query).
