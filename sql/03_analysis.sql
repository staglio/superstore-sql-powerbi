USE superstore;
SELECT * FROM orders LIMIT 10;




-- Query 1: overall Superstore performance
SELECT
    ROUND(SUM(sales), 2) AS total_sales, 
    ROUND(SUM(profit), 2) AS total_profit, 
    ROUND(SUM(profit) / SUM(sales) * 100, 2)  AS margin_pct,
    COUNT(DISTINCT order_id) AS n_orders
FROM orders;
-- Total sales $2,297,201.07 across 5,009 orders, generating $286,397.79 profit.
-- Overall margin is 12.47% -- healthy revenue but thin profitability,
-- which frames the rest of the analysis: where is the margin leaking?

-- Query 2: Margin by sub-category
SELECT 
    category, 
    sub_category,
    ROUND(SUM(sales), 2) AS total_sales, 
    ROUND(SUM(profit), 2) AS total_profit, 
    ROUND(SUM(profit) / SUM(sales) * 100, 2)  AS margin_pct
    FROM orders
    GROUP BY category, sub_category
    ORDER BY total_profit ASC;
-- Three sub-categories operate at a loss: Tables (-8.56%, -$17,726),
-- Bookcases (-3.02%, -$3,473), and Supplies (-2.55%, -$1,189).
-- Tables is the dominant problem -- its loss alone exceeds the other two combined
-- by a factor of four, on $206,966 of sales.
-- Machines is also notable: $189,239 in sales yielding only 1.79% margin.
-- Next: is deep discounting the driver? (see Query 3)

-- Query 3: Discount bands vs margin
SELECT 
    CASE 
        WHEN discount = 0 THEN '0%'
        WHEN discount <= 0.20 THEN '1-20%'
        ELSE '>20%'
	END AS discount_band, 
    COUNT(*) AS n_rows, 
	ROUND(SUM(sales), 2) AS total_sales, 
    ROUND(SUM(profit), 2) AS total_profit, 
    ROUND(SUM(profit) / SUM(sales) * 100, 2)  AS margin_pct
    FROM orders 
    GROUP BY discount_band
    ORDER BY discount_band; 
-- Margin degrades sharply with discount depth: 29.51% at zero discount,
-- 11.91% in the 1-20% band, and -37.32% above 20%.
-- The >20% band (1,393 line items, $362,770 sales) destroyed $135,376 in profit.
-- Discounting beyond 20% is loss-making, not margin-thinning -- this is the
-- single largest lever on the company's 12.47% overall margin.

-- Query 4: Regions below average margin
WITH margin_by_region AS (
    SELECT
        region,
        SUM(sales)                      AS total_sales,
        SUM(profit)                     AS total_profit,
        SUM(profit) / SUM(sales) * 100  AS margin_pct
    FROM orders
    GROUP BY region
)
SELECT
    region,
    ROUND(total_sales, 2)   AS total_sales,
    ROUND(total_profit, 2)  AS total_profit,
    ROUND(margin_pct, 2)    AS margin_pct,
    ROUND((SELECT AVG(margin_pct) FROM margin_by_region), 2) AS benchmark_pct
FROM margin_by_region
WHERE margin_pct < (SELECT AVG(margin_pct) FROM margin_by_region)
ORDER BY margin_pct ASC;

-- Two of four regions fall below the cross-region average margin, and they are underperforming their peers:
-- Central (7.92%, $501,240 sales) and South (11.93%, $391,722 sales).
-- Central is the clear underperformer -- roughly 4.5pp below the overall
-- company margin of 12.47% despite being the second-largest region by sales.
-- Note: benchmark is the unweighted mean of regional margins, comparing
-- regions against each other rather than against the volume-weighted company margin.
    
    