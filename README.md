# Superstore Sales Analysis — SQL + Power BI

An end-to-end analytics project: raw CSV → cleaned data in MySQL → SQL analysis → Power BI dashboard.

**Guiding business question:** *The Superstore generates strong revenue but retains little of it as profit. Where is margin being lost, and which levers should be corrected?*

---

## Key Findings

| Finding | Evidence |
|---|---|
| Overall margin is thin | **12.47%** — $2,297,201 in sales yielding $286,398 in profit across 5,009 orders |
| Discounting above 20% is loss-making, not margin-thinning | Margin falls from **+29.51%** (no discount) to **+11.91%** (1–20%) to **−37.32%** (>20%) |
| The >20% band destroyed profit outright | 1,393 line items, $362,770 in sales, **−$135,376 profit** |
| Three sub-categories operate at a loss | Tables (−8.56%, −$17,726), Bookcases (−3.02%, −$3,473), Supplies (−2.55%, −$1,189) |
| Tables dominates the loss | Its loss alone is roughly 4× the other two combined, on $206,966 of sales |
| Two of four regions underperform their peers | Central (7.92%) and South (11.93%), against a cross-region average of 12.07% |

**Headline conclusion:** discount depth is the single largest lever on profitability. The >20% discount band alone destroyed $135,376 in profit — equivalent to roughly 47% of the company's total profit for the period.

---

## Tech Stack

- **MySQL 8** (MySQL Workbench) — staging, typed storage, analytical queries, BI view
- **Python / pandas** — CSV parsing and pre-cleaning
- **Power BI Desktop** — data model, DAX measures, dashboard

---

## Dataset

**Sample Superstore** — [Kaggle](https://www.kaggle.com/datasets/vivek468/superstore-dataset-final)

- 9,994 rows × 21 columns, covering **January 2014 – December 2017**
- One row = one **order line item**, not one order (9,994 line items across 5,009 distinct orders)
- Geography: United States only, 49 states
- No nulls, no duplicate rows

---

## Repository Structure

```
superstore-sql-powerbi/
├── data/
│   ├── superstore.csv              # raw Kaggle export (comma-delimited)
│   └── orders_clean.csv            # pandas output (semicolon-delimited, ISO dates)
├── python/
│   └── data_cleaning.ipynb         # pandas parsing and cleaning
├── sql/
│   ├── 01_import.sql               # database + VARCHAR staging table
│   ├── 02_cleaning.sql             # typed table + conversion + row-count checks
│   ├── 03_analysis.sql             # four analytical queries with findings
│   └── 04_view.sql                 # BI-facing view
├── powerbi/
│   └── main.pbix                   # Power BI report
└── README.md
```

---

## Pipeline

### 1. Cleaning (pandas)

Cleaning was moved to pandas after the MySQL import wizard failed to parse the raw CSV correctly (see *Challenges*). Transformations applied, all verifiable by diffing `superstore.csv` against `orders_clean.csv`:

- Column names lowercased, spaces replaced with underscores (`Order Date` → `order_date`)
- Dates parsed from American `M/D/YYYY` to ISO `YYYY-MM-DD` (`11/8/2016` → `2016-11-08`)
- Numeric columns cast to float / int
- Whitespace stripped from text fields
- **Exported with `;` as delimiter** rather than `,`

The delimiter change is the key decision. Commas are common in product names (2,221 rows), while semicolons are rare (6 rows, all one product). pandas automatically quotes those few fields on export, so switching delimiters removes the ambiguity between "comma inside a product name" and "comma separating columns", instead of relying on the import wizard's handling of quotes inside 2,000+ fields.

### 2. Staging import (`sql/01_import.sql`)

`orders_clean.csv` is loaded into `orders_raw`, a staging table where **every column is `VARCHAR`**. This is deliberate: casting at import time causes the load to fail on the first malformed value with no usable indication of which row is responsible. Staging as text separates *did the data arrive?* from *is the data valid?*.

Verified with `SELECT COUNT(*) FROM orders_raw;` → expected 9,994.

### 3. Typed table (`sql/02_cleaning.sql`)

`orders` mirrors the staging table with correct types — `DATE` for dates, `DECIMAL(10,2)` for monetary values, `INT` for counts — populated via `INSERT ... SELECT` with explicit `CAST` and `STR_TO_DATE`, plus `TRIM()` on text columns.

```sql
INSERT INTO orders
SELECT
    CAST(row_id AS UNSIGNED),
    order_id,
    STR_TO_DATE(order_date, '%Y-%m-%d'),
    STR_TO_DATE(ship_date,  '%Y-%m-%d'),
    TRIM(ship_mode),
    ...
    CAST(sales    AS DECIMAL(10,2)),
    CAST(quantity AS UNSIGNED),
    CAST(discount AS DECIMAL(5,2)),
    CAST(profit   AS DECIMAL(10,2))
FROM orders_raw;
```

Two post-load checks confirm the conversion held:

```sql
SELECT COUNT(*) FROM orders;                          -- expect 9,994
SELECT COUNT(*) FROM orders WHERE order_date IS NULL; -- expect 0
```

The second check matters more than it looks: `STR_TO_DATE` returns `NULL` on a format mismatch rather than erroring, so a wrong format string would silently null out an entire column without the insert ever failing.

### 4. Analysis (`sql/03_analysis.sql`)

Four queries, each with the business question and the finding recorded as inline comments so the file reads as an analysis rather than a script.

1. **Overall KPIs** — sales, profit, margin, distinct order count
2. **Margin by sub-category** — `GROUP BY category, sub_category`, ordered by profit ascending so loss-makers surface first
3. **Discount bands vs margin** — `CASE WHEN` bucketing into 0% / 1–20% / >20%
4. **Regions below average margin** — CTE

The CTE in query 4 earns its place: per-region margin must be computed before each region can be compared against the average of those margins.

```sql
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
```

### 5. BI view (`sql/04_view.sql`)

```sql
CREATE VIEW vw_sales_summary AS
SELECT order_date, region, state, category, sub_category,
       segment, sales, profit, discount, quantity
FROM orders;
```

Power BI consumes the view rather than the base table. This decouples the reporting layer from the table structure, exposes only the ten columns the dashboard needs (dropping customer names, IDs, postal codes and product names that would only bloat the model), and follows the standard pattern of treating views as the interface between database and BI tool.

### 6. Dashboard (`powerbi/main.pbix`)

Single-page report connected to `vw_sales_summary`.

**DAX measures:**

```dax
Total Sales  = SUM(vw_sales_summary[sales])
Total Profit = SUM(vw_sales_summary[profit])
Margin %     = DIVIDE(SUM(vw_sales_summary[profit]), SUM(vw_sales_summary[sales]))
```

`DIVIDE` is used instead of `/` so division by zero returns blank rather than an error.

**Calculated column** replicating the SQL bucketing, keeping the banding logic consistent across both layers:

```dax
Discount Band =
SWITCH(
    TRUE(),
    [discount] = 0,     "0%",
    [discount] <= 0.20, "1-20%",
    ">20%"
)
```

**Visuals:**

| Visual | Fields | Purpose |
|---|---|---|
| 3 × Card | Total Sales, Total Profit, Margin % | Headline KPIs |
| Clustered bar (horizontal) | `sub_category` × Total Profit | Loss-makers, with rule-based conditional formatting on Total Profit |
| Clustered column (vertical) | `Discount Band` × Margin % | The central finding — the margin cliff past 20% |
| Filled map | `state`, coloured by Total Profit | Geographic distribution of profitability |

Horizontal bars for sub-category (17 categories with long labels); vertical columns for discount band (3 short labels, and the vertical orientation reads as a drop). Both use rule-based rather than gradient conditional formatting, so negative values render as a distinct colour rather than merely a darker shade.

---

## Challenges & Resolutions

The cleaning phase took considerably longer than planned. Two distinct problems surfaced; in both cases the diagnosis is more instructive than the fix.

### CSV column shift on import

**Symptom:** `INSERT ... SELECT` failed with `Error 1366: Incorrect DECIMAL value`, MySQL reporting "row -1" — no usable row reference.

**Diagnosis:** rather than guessing at the offending value, the staging columns were validated against expected numeric patterns *before* casting:

```sql
SELECT sales FROM orders_raw
WHERE sales NOT REGEXP '^-?[0-9]*\\.?[0-9]+$' OR sales = '' OR sales IS NULL
LIMIT 10;
```

This returned text fragments — `"Executive Red"`, `"Black"`, `"Light Blue"` — in the `sales` column. Those are product-name content, not malformed numbers, meaning the columns had shifted rather than the values being dirty.

**Root cause:** product names in the raw file contain embedded commas and literal quote characters. The import wizard split those fields on their internal commas instead of treating the quoted field as one value, shifting every subsequent column one position right.

**Resolution**: cleaning moved to pandas, whose parser implements RFC-compliant CSV quoting, and the intermediate file was exported with a semicolon delimiter, so only 6 fields still need quoting instead of 2,000+.

**Takeaway:** a cast error is a symptom, not a diagnosis. Validating source data against an expected pattern isolates the real problem far faster than re-running the cast and reading a generic message.

### Date format mismatch after re-export

**Symptom:** `Error 1411: Incorrect datetime value: '2016-11-08' for function str_to_date`.

**Cause:** `pd.to_datetime()` converts the date columns to datetime objects, and `to_csv()` writes those in ISO format — so the intermediate file carries `2016-11-08` while the SQL format string still expected the original `M/D/YYYY`.

**Resolution:** format string updated to `'%Y-%m-%d'`.

**Takeaway:** each transformation step can change the shape of data downstream of it. A format assumption made at step one does not automatically survive to step three.

---

## Methodology Notes

**Order count vs row count.** Each row is a line item, so order volume uses `COUNT(DISTINCT order_id)` (5,009) rather than `COUNT(*)` (9,994). The latter would roughly double the reported order count.

**What "margin" means here.** Margin is total profit over total sales using the dataset's `Profit` field. That field nets out product cost and discount effects but not operating overhead, so it sits between a gross and a net margin without cleanly being either. Stated precisely: *profit margin of 12.47%, calculated as total profit over total sales using the dataset's profit field.*

**Benchmark choice in the regional analysis.** Query 4 compares each region against the unweighted mean of the four regional margins (12.07%), answering *which regions underperform their peers?* — as distinct from the volume-weighted company margin (12.47%), which would answer *which regions drag down the overall result?*. Both regions identified fall below either benchmark, so the conclusion is robust to the choice.

**Association, not causation.** Deep discounts are strongly associated with negative margins, but the data cannot establish that discounting *causes* the losses. Heavily discounted items may be disproportionately low-margin products, or clearance of slow movers — discount depth and poor margin could share a common cause. Separating the two would require product-level cost data the dataset does not contain.

**Geographic and temporal scope.** United States only, 49 states, 2014–2017. Conclusions do not generalise to other markets or to current conditions.

**Synthetic data.** Sample Superstore is a synthetic dataset. The findings demonstrate analytical method; they are not claims about a real business.

---

## Reproducing

1. Place `superstore.csv` in `data/`
2. Run `python/data_cleaning.ipynb` to produce `data/orders_clean.csv`
3. Execute `sql/01_import.sql`, then import `orders_clean.csv` into `orders_raw` via the Table Data Import Wizard (**field separator: `;`**)
4. Verify: `SELECT COUNT(*) FROM orders_raw;` → 9,994
5. Execute `sql/02_cleaning.sql`, then `sql/04_view.sql`
6. Run `sql/03_analysis.sql` to reproduce the findings
7. Open `powerbi/main.pbix` and point the connection at your local MySQL instance

---

## Possible Extensions

- **Time dimension** — monthly sales and margin trend via `DATE_FORMAT(order_date, '%Y-%m')`, with a window function for month-over-month change. The dataset spans four full years and none of that is currently used.
- **Discount concentration by sub-category** — average discount per sub-category cross-referenced against margin, to test directly whether the three loss-makers are also the most heavily discounted.
- **Shipping analysis** — `ship_mode` and the order-to-ship interval are present in `orders` but unused.
- **Customer segmentation** — repeat-purchase behaviour by `segment` and `customer_id`.

