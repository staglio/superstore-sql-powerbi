-- Creating the final "orders" table

CREATE TABLE orders (
    row_id INT,
    order_id VARCHAR(50),
    order_date DATE,
    ship_date DATE,
    ship_mode VARCHAR(50),
    customer_id VARCHAR(50),
    customer_name VARCHAR(100),
    segment VARCHAR(50),
    country VARCHAR(50),
    city VARCHAR(100),
    state VARCHAR(100),
    postal_code VARCHAR(20),
    region VARCHAR(50),
    product_id VARCHAR(50),
    category VARCHAR(50),
    sub_category VARCHAR(50),
    product_name VARCHAR(255),
    sales DECIMAL(10,2),
    quantity INT,
    discount DECIMAL(5,2),
    profit DECIMAL(10,2)
);

-- Populating the table from "orders_raw"

-- Quality check: sales must be numeric before the CAST below.
-- Returns zero rows against a correctly imported orders_clean.csv.
-- (Historically this surfaced product-name fragments in `sales`, caused by the
--  import wizard splitting product names on their embedded commas -- see README.)

SELECT sales FROM orders_raw
WHERE sales NOT REGEXP '^-?[0-9]*\\.?[0-9]+$' OR sales = '' OR sales IS NULL
LIMIT 10;

INSERT INTO orders
SELECT
    CAST(row_id AS UNSIGNED),
    order_id,
    STR_TO_DATE(order_date, '%Y-%m-%d'),
    STR_TO_DATE(ship_date, '%Y-%m-%d'),
    TRIM(ship_mode),
    customer_id,
    TRIM(customer_name),
    TRIM(segment),
    TRIM(country),
    TRIM(city),
    TRIM(state),
    postal_code,
    TRIM(region),
    product_id,
    TRIM(category),
    TRIM(sub_category),
    TRIM(product_name),
    CAST(sales AS DECIMAL(10,2)),
    CAST(quantity AS UNSIGNED),
    CAST(discount AS DECIMAL(5,2)),
    CAST(profit AS DECIMAL(10,2))
FROM orders_raw;

-- Verify that the conversion worked
SELECT COUNT(*) FROM orders; 
SELECT COUNT(*) FROM orders WHERE order_date IS NULL; 