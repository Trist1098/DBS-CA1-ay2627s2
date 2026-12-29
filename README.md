# ST0525 Database Systems CA1

## Run from the submitted database backup

For the final submission, create a fresh PostgreSQL database and restore the plain SQL file inside `TristanChowTianRui_Db.zip` using pgAdmin's Query Tool or `psql -v ON_ERROR_STOP=1 -d your_database -f TristanChowTianRui_Backup.sql`. The final backup includes the schema, all eight functions, and the supplied data. Set the matching credentials in `ecommerce/.env` using `.env.local.template`, then run `npm ci` and `npm start` from `ecommerce`.

The steps below also support building the database from the original course backup.

## Run the starter locally

1. Install Node.js with npm and PostgreSQL 18. The December verification uses Node.js 22.21.0 and PostgreSQL 18.3.
2. Create a new development database. In pgAdmin, choose **Restore** on that database and select the supplied `ecommerce_db_restore.sql` using the **Custom or tar** format. The course file is a custom-format backup.
3. In the `ecommerce` directory, copy `.env.local.template` to `.env`. Set the database host, port, user, password, and name to match your local database. Set `JWT_SECRET` to a random secret. Use port 5432 for a default PostgreSQL installation or 55432 for the isolated CA1 instance.
4. Install the schema and routines in the order below. Then run `npm ci` and `npm start` from `ecommerce`. Open `http://localhost:3000/` or use the port set in `.env`.
5. Use the course fixture accounts `admin` and `johnsmith` to check sign-in as an administrator and customer. The course demo uses `Password1!`. The restored baseline contains 20 products.

## Add the review and comment tables

After restoring the original starter backup, open [shop-reviews-and-replies.sql](ecommerce/sql/shop-reviews-and-replies.sql) in the pgAdmin Query Tool for your development database and run it once. The script adds two tables and their indexes. See the [database design](docs/shop-data-design.md) for the full ERD and design decisions.

The schema enforces review uniqueness, rating and text constraints, same-review parent references, deleted placeholders, and cascade deletion of a review's comment tree.

After creating the two tables, run the [combined functions export](ecommerce/functions_%26_stored_procedures.sql) to install all eight functions together. The individual routine and test scripts are listed below for reference and verification.

## Install and test the review routines

1. After applying the schema, run [review_routines.sql](ecommerce/sql/review_routines.sql) in pgAdmin.
2. On a development database restored from the starter, run [test_review_routines.sql](ecommerce/tests/test_review_routines.sql). Use the **Messages** tab to inspect the outcomes. The script rolls back its test rows.

The functions take a member ID for direct SQL testing. The app supplies that ID from its verified login. The ownership check is part of the same database statement that changes or deletes the review. A request targeting another member's review gets the same result as a missing review.

## Install and test the comment routines

1. After installing the review routines, run [comment_routines.sql](ecommerce/sql/comment_routines.sql) in pgAdmin.
2. On a development database restored from the starter, run [test_comment_routines.sql](ecommerce/tests/test_comment_routines.sql). Check the **Messages** tab for the results. The script rolls back its test rows.

`get_comments` returns parents before their descendants, with a depth of 0 for root comments. The deleted row retains its ID and position. The result displays **Comment deleted** and omits the original author's details.

## Install and test the sales summary

Run [sales_summary.sql](ecommerce/sql/sales_summary.sql) in pgAdmin, then run [test_sales_summary.sql](ecommerce/tests/test_sales_summary.sql) against the original seed data. The tests are read-only.

```sql
SELECT jsonb_pretty(public.get_sale_order_summary(
    '2025-01-01', '2025-03-01', 'M', 'Classic Bottle', 'COMPLETED', 'product', 'order_count'
));
```

The SQL function defaults to completed orders across all dates, grouped by member and sorted by latest order. Explicit `NULL` for status includes all statuses. Dates are inclusive and can be combined with gender and product type. Group by `none`, `member`, or `product`. The dashboard's standard sorts are `order_date`, `total_amount`, `customer_name`, and `status`. Grouping also enables `order_count` and `name`.

The response contains overall `metrics`, a sorted `groups` array, and the detailed order-item `rows` used by the dashboard table and CSV. The dashboard starts ungrouped with All Statuses and dates from six months ago to today. Group by Member or Product keeps that group's rows together. An order or customer counts once in the overall totals if they have at least one matching line. The dashboard uses the starter card calculation, dividing completed item value by all distinct matching orders. The SQL result also provides the completed-only average.

## Verify overlapping requests

On a development database with the supplied accounts and no existing John/product 1 review, run `node tests/verify-concurrency.js` from `ecommerce`. It opens separate database connections and checks PostgreSQL's actual lock waits before allowing each transaction to commit. It verifies duplicate submissions, reply versus parent deletion in both orders, and comment creation versus review deletion. The temporary review and comments are removed afterwards.

## Try the app

- Sign in as `johnsmith`. From Products, write a review for **HydroMax Classic 500ml**, which appears in one of John's completed orders. Use **My reviews** to edit it. Keep this review for the next step.
- Sign in as `janetaylor`. Open **Read reviews** on the same product and comment on John's review. Sign in as John to reply. Sign back in as Jane and delete her original comment. The reply should still appear under **Comment deleted**.
- Sign in as `admin`. Filter **1–10 January 2025** and click **Search**. Expect four order-item rows across two distinct orders and SGD 156.30 total revenue. Try grouping by product to reorder the same rows. **Export CSV** downloads the displayed results.

## Verification

See [verification notes](docs/verification/Review.md) for the earlier November checks and the December integration results.
