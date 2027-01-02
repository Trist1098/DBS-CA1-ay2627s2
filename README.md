# ST0525 Database Systems CA1

## Restore the final database in pgAdmin

1. Extract `TristanChowTianRui_Backup.sql` from `TristanChowTianRui_Db.zip`.
2. In pgAdmin, right-click Databases → Create → Database. Name it `ecommerce_ca1` and click Save.
3. Right-click the new database and choose Restore. Under General, choose Custom or tar and select the extracted file. It is a Custom archive with the course’s `.sql` filename.
4. Under Data Options → Do not save, turn on Owner and Privileges. Keep Only data and Only schema off.
5. Click Restore. Wait for Process completed, then refresh the database. Under Schemas → public, expect 7 tables and 8 functions. The seed data contains 20 products, 31 orders and 51 order items.

## Start the app

1. Install PostgreSQL 18, pgAdmin and Node.js 22, then restore the database using the steps above.
2. In the code folder, open `ecommerce`. Copy `.env.local.template` to `.env`.
3. Set `DB_HOST`, `DB_PORT`, `DB_USER`, `DB_PASSWORD` and `DB_NAME` to match the database you restored. Set `JWT_SECRET` to a random local value.
4. Open a terminal in `ecommerce` and run `npm ci`.
5. Run `npm start` and leave the terminal open.
6. Open [localhost:3000](http://localhost:3000/) or the port in `.env`. The starter accounts `admin`, `johnsmith` and `janetaylor` use the fixture password `Password1!`.

## Run the SQL tests in pgAdmin

1. Restore a separate copy of the database for testing.
2. Open the Query Tool for that copy. Open and execute [test_review_routines.sql](ecommerce/tests/test_review_routines.sql). In Messages, check that review creation, ownership checks and duplicate prevention passed.
3. Open and execute [test_comment_routines.sql](ecommerce/tests/test_comment_routines.sql) and [test_comment_depth.sql](ecommerce/tests/test_comment_depth.sql). In Messages, check that deletion and nesting passed, including the 1,000-comment test.
4. Open and execute [test_sales_summary.sql](ecommerce/tests/test_sales_summary.sql). In Messages, check the January totals and the rejected customer, revoked-admin and invalid-filter cases. The role change is rolled back.

## Check simultaneous requests

1. Use the test database with no existing review by `johnsmith` for product 1. Point `.env` at this database.
2. Open a terminal in `ecommerce` and run `node tests/verify-concurrency.js`.
3. Check that all four scenarios pass. The script removes its test review and comments.

## Try the app

### Reviews and comments

1. Sign in as `johnsmith`. Open Products and write a review for HydroMax Classic 500ml.
2. Open My reviews and edit the review. Leave it there for the comment test.
3. Sign in as `janetaylor`. Open Read reviews for the same product and comment on John’s review.
4. Sign in as `johnsmith` and reply. Sign in as `janetaylor` again and delete the original comment. Check that Comment deleted appears above John’s reply.
5. Sign in as `johnsmith` and delete the last reply. Check that the thread disappears. Delete the review from My reviews.

### Sales dashboard

1. Sign in as `admin` and open Sales Order Summary.
2. Set the date range to 1–10 January 2025 and click Search. Expect 4 item rows, 2 orders, S$156.30 revenue and a S$78.15 average.
3. Group by Product or Member to check how the matching rows are ordered. Click Export CSV and compare the exported rows with the table. Expect ISO timestamps such as `2025-01-05T10:00:00`.
4. Clear both dates and select All Categories, All Genders and All Statuses. Click Search. Expect 28 orders with items across 51 rows. Orders #29, #30 and #31 have no items in the starter data.
