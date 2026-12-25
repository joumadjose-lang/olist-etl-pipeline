-- Builds the star schema (dwh) from the cleaned staging tables.
-- Safe to run several times: every table is dropped and rebuilt, so nothing is ever duplicated.

CREATE SCHEMA IF NOT EXISTS dwh;

DROP TABLE IF EXISTS dwh.fact_orders;
DROP TABLE IF EXISTS dwh.dim_customer;
DROP TABLE IF EXISTS dwh.dim_product;
DROP TABLE IF EXISTS dwh.dim_seller;
DROP TABLE IF EXISTS dwh.dim_date;

-- Customer dimension
CREATE TABLE dwh.dim_customer (
    customer_key   SERIAL PRIMARY KEY,
    customer_id    TEXT UNIQUE NOT NULL,
    customer_city  TEXT,
    customer_state TEXT
);
INSERT INTO dwh.dim_customer (customer_id, customer_city, customer_state)
SELECT customer_id, customer_city, customer_state
FROM staging.customers
ORDER BY customer_id;

-- Product dimension
CREATE TABLE dwh.dim_product (
    product_key                   SERIAL PRIMARY KEY,
    product_id                    TEXT UNIQUE NOT NULL,
    product_category_name         TEXT,
    product_category_name_english TEXT
);
INSERT INTO dwh.dim_product (product_id, product_category_name, product_category_name_english)
SELECT product_id, product_category_name, product_category_name_english
FROM staging.products
ORDER BY product_id;

-- Seller dimension
CREATE TABLE dwh.dim_seller (
    seller_key   SERIAL PRIMARY KEY,
    seller_id    TEXT UNIQUE NOT NULL,
    seller_city  TEXT,
    seller_state TEXT
);
INSERT INTO dwh.dim_seller (seller_id, seller_city, seller_state)
SELECT seller_id, seller_city, seller_state
FROM staging.sellers
ORDER BY seller_id;

-- Date dimension: one row per purchase date of a delivered order
CREATE TABLE dwh.dim_date (
    date_key    SERIAL PRIMARY KEY,
    order_date  DATE UNIQUE NOT NULL,
    year        INT,
    quarter     INT,
    month       INT,
    month_name  TEXT,
    day         INT,
    day_of_week TEXT
);
INSERT INTO dwh.dim_date (order_date, year, quarter, month, month_name, day, day_of_week)
SELECT d,
       EXTRACT(YEAR FROM d)::INT,
       EXTRACT(QUARTER FROM d)::INT,
       EXTRACT(MONTH FROM d)::INT,
       TRIM(TO_CHAR(d, 'Month')),
       EXTRACT(DAY FROM d)::INT,
       TRIM(TO_CHAR(d, 'Day'))
FROM (SELECT DISTINCT order_purchase_timestamp::DATE AS d FROM staging.orders) AS dates
ORDER BY d;

-- Fact table: one row per order item (delivered orders only)
CREATE TABLE dwh.fact_orders (
    order_item_surrogate SERIAL PRIMARY KEY,
    order_id      TEXT NOT NULL,
    order_item_id INT  NOT NULL,
    customer_key  INT REFERENCES dwh.dim_customer (customer_key),
    product_key   INT REFERENCES dwh.dim_product (product_key),
    seller_key    INT REFERENCES dwh.dim_seller (seller_key),
    date_key      INT REFERENCES dwh.dim_date (date_key),
    price         NUMERIC(10, 2),
    freight_value NUMERIC(10, 2),
    payment_value NUMERIC(10, 2),  -- total paid for the whole order, repeated on each of its items
    payment_type  TEXT,
    -- order-level delivery and satisfaction fields, repeated on each item of the order
    delivery_days  NUMERIC(6, 1),  -- days from purchase to delivery to the customer
    estimated_days NUMERIC(6, 1),  -- days from purchase to the delivery date promised to the customer
    is_late        BOOLEAN,        -- delivered after the promised date
    review_score   INT,            -- 1 to 5 stars (most recent review of the order)
    UNIQUE (order_id, order_item_id)
);
INSERT INTO dwh.fact_orders (order_id, order_item_id, customer_key, product_key, seller_key,
                             date_key, price, freight_value, payment_value, payment_type,
                             delivery_days, estimated_days, is_late, review_score)
SELECT i.order_id,
       i.order_item_id,
       c.customer_key,
       p.product_key,
       s.seller_key,
       d.date_key,
       i.price,
       i.freight_value,
       pay.payment_value,
       pay.payment_type,
       ROUND((EXTRACT(EPOCH FROM o.order_delivered_customer_date - o.order_purchase_timestamp) / 86400)::NUMERIC, 1),
       ROUND((EXTRACT(EPOCH FROM o.order_estimated_delivery_date - o.order_purchase_timestamp) / 86400)::NUMERIC, 1),
       o.order_delivered_customer_date::DATE > o.order_estimated_delivery_date::DATE,
       r.review_score
FROM staging.order_items i
JOIN staging.orders o        ON o.order_id = i.order_id
JOIN dwh.dim_customer c      ON c.customer_id = o.customer_id
JOIN dwh.dim_product p       ON p.product_id = i.product_id
JOIN dwh.dim_seller s        ON s.seller_id = i.seller_id
JOIN dwh.dim_date d          ON d.order_date = o.order_purchase_timestamp::DATE
LEFT JOIN staging.payments pay ON pay.order_id = i.order_id
LEFT JOIN staging.reviews r    ON r.order_id = i.order_id
ORDER BY i.order_id, i.order_item_id;
