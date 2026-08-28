CREATE VIEW vw_sales_summary AS
SELECT
    order_date,
    region,
    state,
    category,
    sub_category,
    segment,
    sales,
    profit,
    discount,
    quantity
FROM orders;

SELECT * FROM vw_sales_summary LIMIT 10;
SELECT COUNT(*) FROM vw_sales_summary;