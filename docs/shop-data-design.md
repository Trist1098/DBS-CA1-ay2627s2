# CA1 database design

The [seven-table ERD](shop-relationships.mmd) represents the schema restored from the supplied backup plus the new review and comment tables. It shows optional participation where the database allows it. For instance, `sale_order.member_id` is nullable and the starter contains orders with zero line items. The original five tables retain their supplied definitions.

## Review

| Field | Rule |
|---|---|
| `id` | Generated primary key |
| `member_id`, `product_id` | Required foreign keys. The pair is unique, so repeat purchases share one editable review. |
| `rating` | Required integer from 1 to 5 |
| `review_text` | Required text containing at least one non-whitespace character |
| `created_at`, `updated_at` | Required timestamps with time zone. Both start at creation time. The update routine will maintain `updated_at`. |

A review's ID determines its author, product, rating, text, and timestamps. The member and product pair also determines the entire row and is a candidate key. The member ID alone and product ID alone do not determine any review details. Member names, product names, and purchase status remain in their source tables. The review creation routine will check for a matching completed purchase. Edits will apply to rating and text.

## Comment

| Field | Rule |
|---|---|
| `id` | Generated primary key |
| `member_id` | Required foreign key to the author |
| `review_id` | Foreign key to the review for a top-level comment |
| `parent_comment_id` | Foreign key to the parent for a reply. A comment cannot parent itself. |
| `comment_text`, `deleted_at` | A visible comment has nonblank text and no deletion timestamp. A deleted comment has a deletion timestamp and its text is cleared. |
| `created_at` | Required timestamp with time zone |

A check constraint requires exactly one of `review_id` and `parent_comment_id`. A top-level comment points to its review. A reply points to its parent, and the parent chain leads to the review. This keeps replies in 3NF by removing the redundant review ID that could be derived from the parent.

`create_comment` walks from the selected parent up to the root and checks that the root belongs to the requested review. `get_comments` starts from the review's top-level comments and follows the links down. Indexes on both foreign keys support the lookups.

Deleting an individual comment clears its text. A deleted parent appears as **Comment deleted** while an active reply depends on it. A fully deleted branch disappears from the discussion. The routines check ownership, reject new replies directly to deleted comments, and keep a reply's parent fixed after creation. Members reply to comments written by other members. The review author may reply to someone else's comment on their review, while other members can also start threads there. Deleting an entire review cascades to its top-level comments and then down the parent links.

## Prepare the report diagram

The report shows the same relationships as crow’s-foot connectors. A circle marks an optional relationship, double bars mean exactly one, and a crow’s foot means many.
