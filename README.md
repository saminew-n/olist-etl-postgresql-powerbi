# Olist E-Commerce: End-to-End ETL Pipeline & Power BI Dashboard

An end-to-end data project that takes **9 raw CSV files (1.5M+ rows)** from a real Brazilian e-commerce marketplace, cleans and models them in **PostgreSQL**, and turns them into a **3-page Power BI dashboard** that answers real business questions about sales, customers, and delivery performance.

**Tools:** PostgreSQL · pgAdmin · SQL · Power BI · DAX

![Overview page](images/overview.png)

---

## Business Questions

1. How much are we selling, and how is it changing over time?
2. Who are our customers, and do they come back?
3. Is delivery performing well, and where are the problems?

---

## Architecture

The pipeline uses three database layers (schemas), so the original data is always protected and every change can be traced.

```
CSV files (9)
    │
    ▼
extract    → raw data exactly as in the files (all TEXT, no changes)
    │
    ▼  profile + clean
transform  → proper data types, primary keys, cleaned values
    │
    ▼  model
load       → star schema (1 fact + 4 dimensions)
    │
    ▼
Power BI   → relationships, DAX measures, dashboard
```

| File | What it does |
|---|---|
| [`sql/01_extract.sql`](sql/01_extract.sql) | Creates the 3 layers and the raw tables, loads the CSVs, validates row counts |
| [`sql/02_transform.sql`](sql/02_transform.sql) | Profiles each table, fixes data issues, applies types and keys |
| [`sql/03_load.sql`](sql/03_load.sql) | Builds the star schema and runs final validation checks |
| [`powerbi/measures.dax`](powerbi/measures.dax) | All DAX measures used in the dashboard |
| [`powerbi/olist_dashboard.pbix`](powerbi/olist_dashboard.pbix) | The Power BI report file (open with Power BI Desktop) |

---

## Data Quality: What I Found and How I Handled It

Every table was **profiled before cleaning**, so each fix is based on evidence, not guesses.

| Table | Issue found | Decision |
|---|---|---|
| orders | 8 orders marked *delivered* with no delivery date | **Flagged** with a `has_problem` column (not deleted, no invented dates) |
| order_payment | 3 payments with type `not_defined` and value 0.00 | **Excluded** (no real payment information) |
| order_reviews | 814 repeated `review_id`s | Investigated: one review linked to several orders, **not true duplicates**. Kept, with `review_id + order_id` as the key |
| product | 610 products with no category | Labeled **`unknown`** to keep them visible in reports |
| product | 2 products with no weight | Kept as NULL (no guessing) |
| product | Misspelled source columns (`lenght`) | Renamed to `length` |
| category_name | 3 categories with no English translation | **Added** the missing translations |
| geolocation | 1,000,163 rows for only 19,015 zip codes (~52 per zip) | Reduced to **one row per zip code** (average coordinates) and removed points outside Brazil → 19,010 zip codes |

**Validation:** row counts were checked after every load (actual vs. expected), and the final star schema passed a referential integrity check: every sale links to a customer, product, seller, and date (0 broken links).

---

## Star Schema

```
              dim_customer
                   │
   dim_seller ── fact_sales ── dim_product
                   │
               dim_date
```

- **fact_sales**: one row per product sold (112,650 rows), with calculated columns:
  - `total_value` = price + freight
  - `delivery_days` = delivery date − purchase date
  - `is_late` = delivered after the estimated date
- **dim_date**: generated in SQL with `generate_series` (one row per day, 2016–2018)
- **dim_product**: joined with the translation table to show English category names

The model was built in SQL (not Power BI) so it lives in the database and can be reused by any reporting tool.

---

## Dashboard

### 1. Sales Overview
Total sales, orders, average order value, monthly trend, top categories, and sales by state, with states colored **red when late delivery ≥ 10%**.

![Overview](images/overview.png)

### 2. Customer Insights
Total customers, repeat customers, one-time vs. repeat split, and top states by customers.

![Customers](images/customers.png)

### 3. Delivery Performance
Average delivery days, late delivery %, monthly late trend against a 10% target, and delivery days by state.

![Delivery](images/delivery.png)

**DAX approach:** all ratios are calculated as **total ÷ total** (never an average of ratios), and delivery metrics are calculated **per order, not per item**, so orders with many products don't get extra weight.

---

## Key Insights

- **13.59M** in sales from **~99K orders**, with an average order value of **137.75**.
- **Only 3.05% of customers came back** to buy again. Customer retention is the biggest opportunity.
- **Average delivery takes 12.5 days**, and **8.11%** of delivered orders arrived late.
- **RJ**, the second-largest market by sales, has a late delivery rate **above 10%**, which makes it the top priority for shipping improvements.
- Northern states (RR, AP, AM) take **20–29 days** on average, about **3× longer than SP (8.7 days)**.
- Late deliveries spike in **November 2017 (~14%, Black Friday)** and **March 2018 (~21%)**.
- Freight is **16.57%** of sales value.

---

## How to Run

1. Download the dataset from Kaggle: [Brazilian E-Commerce Public Dataset by Olist](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce)
2. Create a PostgreSQL database.
3. Run `sql/01_extract.sql`, then load the CSV files into the `extract` tables (pgAdmin Import, Header = ON).
4. Run `sql/02_transform.sql`, then `sql/03_load.sql`.
5. Open Power BI → Get Data → PostgreSQL → import the 5 tables from the `load` schema.

> Note: 2016 and September 2018 are excluded from monthly trend charts because they contain too few orders to produce reliable percentages.

---

## Author

**Sami Khalid Obeid** · Data Analyst
[LinkedIn](https://www.linkedin.com/in/sami-obeid-ba05542ba)
