const { query } = require("../config/database");

async function create(memberId, reviewId, text, parentId) {
  const result = await query(
    `SELECT c.id, $2::integer AS review_id, c.member_id, c.parent_comment_id,
            c.comment_text, c.created_at, c.deleted_at
     FROM public.create_comment($1, $2, $3, $4) AS c`,
    [memberId, reviewId, text, parentId]
  );
  return result.rows[0];
}

async function remove(memberId, commentId) {
  await query("SELECT public.delete_comment($1, $2)", [memberId, commentId]);
}

module.exports = { create, remove };
