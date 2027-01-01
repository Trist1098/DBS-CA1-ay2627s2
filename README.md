# ST0525 Database Systems CA1

## Restore the final database in pgAdmin

1. Extract `TristanChowTianRui_Backup.sql` from `TristanChowTianRui_Db.zip`.
2. In pgAdmin, right-click **Databases → Create → Database**. Name it `ecommerce_ca1` and click **Save**.
3. Right-click the new database and choose **Restore**. Under **General**, choose **Custom or tar** and select the extracted file. It is a Custom archive with the course’s `.sql` filename.
4. Under **Data Options → Do not save**, turn on **Owner** and **Privileges**. Keep **Only data** and **Only schema** off.
5. Click **Restore**. Wait for **Process completed**, then refresh the database. Under **Schemas → public**, expect **7 tables** and **8 functions**. The seed data contains **20 products**, **31 orders** and **51 order items**.

### Build from the original course backup

1. Follow the same pgAdmin restore steps with the original `ecommerce_db_restore.sql`. It is a Custom archive despite its extension.
2. Open the restored database’s **Query Tool** and run [shop-reviews-and-replies.sql](ecommerce/sql/shop-reviews-and-replies.sql) once.
3. Run [review_routines.sql](ecommerce/sql/review_routines.sql), [comment_routines.sql](ecommerce/sql/comment_routines.sql) and [sales_summary.sql](ecommerce/sql/sales_summary.sql).

### Inspect the schema-only export

1. Create a separate empty database, for example `ecommerce_schema_check`.
2. Select it in pgAdmin and open **Tools → PSQL Tool**.
3. Run `\i 'C:/path/to/functions_&_stored_procedures.sql'` using the full path to the [schema export](ecommerce/functions_%26_stored_procedures.sql).
4. Refresh **Schemas → public**. Expect **7 tables**, **8 functions** and empty tables. Use the full backup for the seeded data.

## Start the app

1. Install PostgreSQL 18, pgAdmin and Node.js 22.
2. In `ecommerce`, copy `.env.local.template` to `.env` using your file explorer or editor.
3. Set the PostgreSQL host, port, username, password and database name in `.env`. Set a random local value for `JWT_SECRET`.
4. Open a terminal in `ecommerce`. Run `npm ci`, then `npm start`.
5. Open [localhost:3000](http://localhost:3000/) or the port set in `.env`. The course accounts `admin`, `johnsmith` and `janetaylor` use the fixture password `Password1!`.

## Verify the review routines

The [review routines](ecommerce/sql/review_routines.sql) are included in the schema-only export. Run [test_review_routines.sql](ecommerce/tests/test_review_routines.sql) in the Query Tool against a fresh development restore. Check the **Messages** tab. The script rolls back its test rows.

The functions take a member ID for direct SQL testing. The app supplies that ID from its verified login. The ownership check is part of the same database statement that changes or deletes the review. A request targeting another member's review gets the same result as a missing review.

## Verify the comment routines

The [comment routines](ecommerce/sql/comment_routines.sql) are included in the schema-only export. Run [test_comment_routines.sql](ecommerce/tests/test_comment_routines.sql) against the same development restore. Run [test_comment_depth.sql](ecommerce/tests/test_comment_depth.sql) to check 1,000 comments and a 40-level reply chain. Check the **Messages** tab. Both scripts roll back their test rows.

`get_comments` returns parents before their descendants, with a depth of 0 for root comments. A deleted comment is shown as **Comment deleted** only while an active reply still needs it. A fully deleted thread disappears.

## Verify the sales summary

The [sales summary](ecommerce/sql/sales_summary.sql) is included in the schema-only export. Run [test_sales_summary.sql](ecommerce/tests/test_sales_summary.sql) against the original seed data. The admin-role test rolls back its temporary role change. The other summary checks are read-only.

The API passes the member ID from its verified login. The SQL function checks that member's current role before reading any sales data. On an existing CA1 development database, open [sales_summary.sql](ecommerce/sql/sales_summary.sql) in that database's pgAdmin Query Tool and execute the whole file before starting this version of the app. This replaces the old seven-argument function.

```sql
SELECT jsonb_pretty(public.get_sale_order_summary(
    (SELECT id FROM public.member WHERE username = 'admin'),
    '2025-01-01', '2025-03-01', 'M', 'Classic Bottle', 'COMPLETED', 'product', 'order_count'
));
```

The SQL function defaults to completed orders across all dates, grouped by member and sorted by latest order. Explicit `NULL` for status includes all statuses. Dates are inclusive and can be combined with gender and product type. Group by `none`, `member`, or `product`. The dashboard's standard sorts are `order_date`, `total_amount`, `customer_name`, and `status`. Grouping also enables `order_count` and `name`.

The response contains overall `metrics`, a sorted `groups` array, and the detailed order-item `rows` used by the dashboard table and CSV. The dashboard starts ungrouped with All Statuses and dates from six months ago to today. Group by Member or Product keeps that group's rows together. An order or customer counts once in the overall totals if they have at least one matching line. With no filters, 28 of the 31 stored orders have items. Orders #29, #30 and #31 have none. The Avg Order Value card uses the SQL result for completed item value divided by distinct completed orders. If no completed orders match, the card displays S$0.00.

## Verify overlapping requests

On a development database with the supplied accounts and no existing John/product 1 review, run `node tests/verify-concurrency.js` from `ecommerce`. It opens separate database connections and checks PostgreSQL's actual lock waits before allowing each transaction to commit. It verifies duplicate submissions, reply versus parent deletion in both orders, and comment creation versus review deletion. The temporary review and comments are removed afterwards.

## Try the app

- Sign in as `johnsmith`. From Products, write a review for **HydroMax Classic 500ml**, which appears in one of John's completed orders. Use **My reviews** to edit it. Keep this review for the next step.
- Sign in as `janetaylor`. Open **Read reviews** on the same product and comment on John's review. Sign in as John to reply. Sign back in as Jane and delete her original comment. The reply should still appear under **Comment deleted**. As John, delete the last reply and check that the thread vanishes.
- Sign in as `admin`. Filter **1–10 January 2025** and click **Search**. Expect four order-item rows, two distinct orders, S$156.30 total revenue and S$78.15 average completed order value. Try grouping by product to reorder the same rows. **Export CSV** downloads the displayed rows with unambiguous timestamps such as `2025-01-05T10:00:00`. Double-click the right edge of the Order Date/Time column in Excel to fit the whole timestamp.

## Verification

The refreshed database ZIP restored seven tables, eight functions, 20 products, 31 orders, 51 order items, and empty review and comment tables. The five starter tables matched the course backup. All four SQL test files and all four concurrency scenarios passed. The app checks exercised three fixture accounts, review ownership, reply deletion and cascade, admin access and the January dashboard totals. The SQL check also rejects a member whose admin role was removed after sign-in.

See [verification notes](docs/verification/Review.md) for the earlier November checks and the December integration results.
