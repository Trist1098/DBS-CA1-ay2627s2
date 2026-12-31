# HydroMax Shop · DBS CA1

## 1. Set up the database

You need PostgreSQL 18 and Node.js 22 with npm. In pgAdmin, create an empty database called `ecommerce_ca1`.

**Using the submission backup?** Unzip `TristanChowTianRui_Db.zip`. Open PowerShell in the folder with the SQL file.

```powershell
psql -X -v ON_ERROR_STOP=1 --single-transaction -h 127.0.0.1 -p 5432 -U postgres -d ecommerce_ca1 -f TristanChowTianRui_Backup.sql
```

Change the port or username if yours is different. If PowerShell can't find `psql`, use `& "C:/Program Files/PostgreSQL/18/bin/psql.exe"` in its place. The backup already has the tables, functions and test data.

**Using the original course backup?** In pgAdmin, restore `ecommerce_db_restore.sql` with **Custom or tar**. On that database, use the Query Tool to run [shop-reviews-and-replies.sql](ecommerce/sql/shop-reviews-and-replies.sql), then [functions_&_stored_procedures.sql](ecommerce/functions_%26_stored_procedures.sql).

**Already have an older CA1 database?** Run [sales_summary.sql](ecommerce/sql/sales_summary.sql) in its Query Tool before starting this version of the app. It replaces the old summary function.

## 2. Run the app

Open PowerShell in the source folder.

```powershell
cd ecommerce
if (-not (Test-Path .env)) { Copy-Item .env.local.template .env }
notepad .env
```

Put your PostgreSQL password in `DB_PASSWORD` and a random string in `JWT_SECRET`. Check that the database name, user and port match your setup. Save the file.

```powershell
npm ci
npm start
```

Open [localhost:3000](http://localhost:3000/). The demo password is `Password1!` for `johnsmith`, `janetaylor` and `admin`.

## 3. Try the main features

- **Reviews.** As `johnsmith`, review **HydroMax Classic 500ml**. Use **My reviews** to edit or delete it. The app rejects a duplicate review or a review for an incomplete order.
- **Comments.** As `janetaylor`, open **Read reviews** for that bottle and comment. Reply as John, then delete the parent comment as Jane. The reply stays under **Comment deleted**.
- **Sales.** As `admin`, search **1–10 January 2025**. You should see four line items, two orders, S$156.30 revenue and S$78.15 average order value. Try **Group by Product** and **Export CSV**.

## SQL checks

Use a fresh copy of the database. Run the [review](ecommerce/tests/test_review_routines.sql), [comment](ecommerce/tests/test_comment_routines.sql) and [sales](ecommerce/tests/test_sales_summary.sql) checks in pgAdmin and look at **Messages**. To test overlapping requests, run `node tests/verify-concurrency.js` from `ecommerce`.

See the [database design](docs/shop-data-design.md) and [test results](docs/verification/Review.md) for more detail.
