# CA1 critical review

Historical verification recorded on 11 November 2026, Singapore time, during an earlier run of the project. The December integration checks are recorded below.

## Evidence added

| Area | Check | Outcome |
|---|---|---|
| Duplicate submissions | Two connections insert the same member/product while the first transaction is open | The second connection waited, then received SQLSTATE 23505 after the first committed. |
| Reply before parent deletion | An open reply transaction holds the parent while another connection deletes it | The deletion waited. The committed reply stayed below the placeholder. |
| Parent deletion before reply | A reply waits behind deletion of its parent | After commit, the reply received P0002. |
| Whole-review deletion | A new comment waits behind deletion of its review | After commit, the new comment received P0002. The existing comment tree was removed. |
| Fresh database | Restore the final plain SQL backup into ecommerce_ca1_restore_audit | All review, comment and sales SQL checks passed. Concurrent checks passed too. |
| Packaged source | Extract Code.zip, npm ci, then normal app.js startup against the fresh database | Required pages/assets and the authenticated customer/admin APIs passed. |
| Hostile inputs | Missing/invalid tokens, spoofed member IDs, malformed JSON, object review text, fractional ratings | Rejected with an appropriate 4xx response. |
| Larger thread | Temporary 100 roots and 900 replies | All 1,000 comments returned. One local measured run took 2.109 ms. The fixture was rolled back. |

The historical results are in [Fresh_Restore_Verification.txt](Fresh_Restore_Verification.txt), [Packaged_App_Verification.txt](Packaged_App_Verification.txt) and [Comment_Load_Check.txt](Comment_Load_Check.txt).

## December integration checks

| Date | Area | Result |
|---|---|---|
| 13 Dec | Review routines | All review SQL checks passed against a fresh course restore. |
| 14 Dec | Review API | HTTP tests passed for signed-in review operations, eligibility, duplicate submissions and ownership. |
| 15 Dec | Review pages | Create, list, edit and delete passed page-script integration checks. |
| 16 Dec | Comment routines | Review and comment SQL checks passed against a fresh restore. |
| 17 Dec | Product discussions | Two-account HTTP and page-script checks verified nested replies, placeholder redaction and deletion. |
| 18 Dec | Sales summary | All three SQL test suites passed. The January example returned two orders across four product groups, worth SGD 156.30. |
| 19 Dec | Admin API | HTTP tests verified admin access, customer rejection and the selected filters and totals. |
| 20 Dec | Sales dashboard | Headless Chrome checks verified filtered totals, chart, CSV download, reset, invalid dates and empty results. |
| 21 Dec | Concurrency | Four concurrency scenarios passed twice on a fresh restore. Test rows were cleaned up, and all three SQL suites passed afterwards. |
| 22 Dec | Setup documentation | README commands and relative file links checked. A fresh source archive was successfully extracted and checked for excluded local credentials and dependencies. A fresh npm ci and startup check remain pending because the execution approval review timed out. |
| 23 Dec | Final SQL export and fresh setup | All eight exported definitions matched the separate scripts and local database. The review, comment and sales SQL checks and concurrency checks passed against a fresh restore using the export. A fresh source extraction, npm ci and normal app startup passed, including both login roles, required pages, the 20-product listing and admin API totals. |

## Decisions to defend

- Reviews are unique per member/product. Existing reviews remain editable after a later order-status change because eligibility is checked at creation.
- Individual comment deletion clears text while retaining the comment's structural position. Placeholder responses omit the author. New direct replies to placeholders are rejected.
- Replies target another member's comment. That extra rule is an explicit design assumption.
- Dashboard orders have at least one matching line. Orders 29, 30 and 31 have no items and therefore do not count in this metric.
- Sales values use current product prices because the supplied schema has no order-line price snapshot.

## Current release checks

| Area | Result |
|---|---|
| Database ZIP | A fresh restore contained seven tables, eight functions and 20 products. The five starter table definitions matched the original backup. |
| SQL and concurrency | All three SQL suites and four concurrency cases passed against the restored backup. |
| Application integration | Three fixture accounts signed in. Review CRUD, ownership, threaded replies, parent deletion, review cascade, dashboard filtering and invalid-date handling passed API checks. |
| Dashboard authorization | The summary checks the current role of the member ID supplied by the authenticated API. Direct SQL calls with a customer, a missing ID or an unknown ID were rejected. A signed-in admin lost access after the role was removed. |

Use the setup and demonstration steps in the README for the practical interview.

## Deep comment threads and dashboard labels

- The [deep-thread SQL test](../../ecommerce/tests/test_comment_depth.sql) creates 1,000 comments with 97 roots. One chain is 40 levels long, with depth numbered 0–39. It verifies depth-first order, rejects deletion by another member, and checks that deleting the root leaves every reply in place and hides the deleted author's details. The test rolls back its fixture.
- On a disposable PostgreSQL 18.3 restore, five runs of `EXPLAIN (ANALYZE, BUFFERS, FORMAT JSON)` around `get_comments` had a median execution time of about 146 ms. Five desktop Chromium runs took a median of 704 ms from navigation to rendering the deepest comment. These numbers describe the local 1,000-comment fixture.
- In a 390 px mobile viewport, the deepest comment's text had about 260 px of usable width. Separating the comment card from its child list stops each parent's padding from narrowing every reply below it.
- A clean `npm ci` and database restore passed all four SQL suites, all four concurrency scenarios, and the site walkthrough. Clicking each of the seven dashboard filter labels focused its control. The January dashboard case and CSV showed the same four order-item rows.
