# ST0525 Database Systems CA1

## Set up the database

Use PostgreSQL 18 and Node.js with npm. The restore was verified with PostgreSQL 18.3 and Node.js 22.21.0. Create a fresh, empty database such as `ecommerce_ca1`, then choose the path for the backup you have.

### Restore the final database ZIP

Extract `TristanChowTianRui_Backup.sql` from `TristanChowTianRui_Db.zip`. Open a terminal in the extracted file's folder and run the following command with your local port, user, and database name.

```powershell
psql -X -v ON_ERROR_STOP=1 --single-transaction -h 127.0.0.1 -p 5432 -U postgres -d ecommerce_ca1 -f TristanChowTianRui_Backup.sql
```

On Windows, you can run `& "C:/Program Files/PostgreSQL/18/bin/psql.exe"` in place of `psql` if it is outside your PATH. The plain dump uses psql commands and includes all seven tables, eight functions, and course seed data. This restore completes the database setup. [PostgreSQL plain backup and restore](https://www.postgresql.org/docs/18/backup-dump.html)

### Build from the original course backup

1. In pgAdmin, right-click the empty database and choose **Restore**. Select the supplied `ecommerce_db_restore.sql` with **Custom or tar** format. The archive restores the five starter tables and seed data.
2. Open the **Query Tool** for that database. Run [shop-reviews-and-replies.sql](ecommerce/sql/shop-reviews-and-replies.sql) once to create the two project tables and their indexes.
3. In the same database, run [review_routines.sql](ecommerce/sql/review_routines.sql), [comment_routines.sql](ecommerce/sql/comment_routines.sql), and [sales_summary.sql](ecommerce/sql/sales_summary.sql). Together they install all eight functions. The [database design](docs/shop-data-design.md) explains the ERD and constraints.

The [CA1 schema-only export](ecommerce/functions_%26_stored_procedures.sql) contains all seven tables, their constraints, and the eight functions. Restore that export into an empty database to inspect the schema. Use the final database ZIP for the seeded accounts, products, and orders.

## Start the app

Open PowerShell in the extracted source folder. Create `.env` from the template if you are setting up the app for the first time.

```powershell
cd ecommerce
if (-not (Test-Path .env)) { Copy-Item .env.local.template .env }
notepad .env
```

Set the database host, port, user, password and name to match the database you restored. The template uses the PostgreSQL default port `5432`. Set a random local value for `JWT_SECRET`.

```powershell
npm ci
npm start
```

Open `http://localhost:3000/` or the port set in `.env`. Use the course fixture accounts `admin` and `johnsmith` to check both login roles. The course demo password is `Password1!`. The restored baseline contains 20 products.

## Verify the review routines

The [review routines](ecommerce/sql/review_routines.sql) are included in the schema-only export. Run [test_review_routines.sql](ecommerce/tests/test_review_routines.sql) in the Query Tool against a fresh development restore. Check the **Messages** tab. The script rolls back its test rows.

The functions take a member ID for direct SQL testing. The app supplies that ID from its verified login. The ownership check is part of the same database statement that changes or deletes the review. A request targeting another member's review gets the same result as a missing review.

## Verify the comment routines

The [comment routines](ecommerce/sql/comment_routines.sql) are included in the schema-only export. Run [test_comment_routines.sql](ecommerce/tests/test_comment_routines.sql) against the same development restore. Run [test_comment_depth.sql](ecommerce/tests/test_comment_depth.sql) to check 1,000 comments and a 40-level reply chain. Check the **Messages** tab. Both scripts roll back their test rows.

`get_comments` returns parents before their descendants, with a depth of 0 for root comments. The deleted row retains its ID and position. The result displays **Comment deleted** and omits the original author's details.

## Verify the sales summary

The [sales summary](ecommerce/sql/sales_summary.sql) is included in the schema-only export. Run [test_sales_summary.sql](ecommerce/tests/test_sales_summary.sql) against the original seed data. The tests are read-only.

The API passes the member ID from its verified login. The SQL function checks that member's current role before reading any sales data. On an existing CA1 development database, open [sales_summary.sql](ecommerce/sql/sales_summary.sql) in that database's pgAdmin Query Tool and execute the whole file before starting this version of the app. This replaces the old seven-argument function.

```sql
SELECT jsonb_pretty(public.get_sale_order_summary(
    (SELECT id FROM public.member WHERE username = 'admin'),
    '2025-01-01', '2025-03-01', 'M', 'Classic Bottle', 'COMPLETED', 'product', 'order_count'
));
```

The SQL function defaults to completed orders across all dates, grouped by member and sorted by latest order. Explicit `NULL` for status includes all statuses. Dates are inclusive and can be combined with gender and product type. Group by `none`, `member`, or `product`. The dashboard's standard sorts are `order_date`, `total_amount`, `customer_name`, and `status`. Grouping also enables `order_count` and `name`.

The response contains overall `metrics`, a sorted `groups` array, and the detailed order-item `rows` used by the dashboard table and CSV. The dashboard starts ungrouped with All Statuses and dates from six months ago to today. Group by Member or Product keeps that group's rows together. An order or customer counts once in the overall totals if they have at least one matching line. The Avg Order Value card uses the SQL result for completed item value divided by distinct completed orders. If no completed orders match, the card displays S$0.00.

## Verify overlapping requests

On a development database with the supplied accounts and no existing John/product 1 review, run `node tests/verify-concurrency.js` from `ecommerce`. It opens separate database connections and checks PostgreSQL's actual lock waits before allowing each transaction to commit. It verifies duplicate submissions, reply versus parent deletion in both orders, and comment creation versus review deletion. The temporary review and comments are removed afterwards.

## Try the app

- Sign in as `johnsmith`. From Products, write a review for **HydroMax Classic 500ml**, which appears in one of John's completed orders. Use **My reviews** to edit it. Keep this review for the next step.
- Sign in as `janetaylor`. Open **Read reviews** on the same product and comment on John's review. Sign in as John to reply. Sign back in as Jane and delete her original comment. The reply should still appear under **Comment deleted**.
- Sign in as `admin`. Filter **1–10 January 2025** and click **Search**. Expect four order-item rows, two distinct orders, S$156.30 total revenue and S$78.15 average completed order value. Try grouping by product to reorder the same rows. **Export CSV** downloads the displayed results.

## Verification

The refreshed database ZIP restored seven tables, eight functions, 20 products, 31 orders, 51 order items, and empty review and comment tables. The five starter tables matched the course backup. All four SQL test files and all four concurrency scenarios passed. The app checks exercised three fixture accounts, review ownership, reply deletion and cascade, admin access and the January dashboard totals. The SQL check also rejects a member whose admin role was removed after sign-in.

See [verification notes](docs/verification/Review.md) for the earlier November checks and the December integration results.
