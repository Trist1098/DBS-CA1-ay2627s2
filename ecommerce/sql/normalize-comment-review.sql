-- Upgrade an existing CA1 database. Run this and comment_routines.sql in one transaction.
-- The previous composite foreign key guarantees each existing reply already has its parent's review.
ALTER TABLE public.comment
    DROP CONSTRAINT comment_parent_same_review,
    DROP CONSTRAINT comment_review_id_key,
    ALTER COLUMN review_id DROP NOT NULL;

UPDATE public.comment
SET review_id = NULL
WHERE parent_comment_id IS NOT NULL;

ALTER TABLE public.comment
    ADD CONSTRAINT comment_review_or_parent CHECK ((review_id IS NULL) <> (parent_comment_id IS NULL)),
    ADD CONSTRAINT comment_parent_comment_id_fkey
        FOREIGN KEY (parent_comment_id) REFERENCES public.comment(id) ON DELETE CASCADE;

DROP INDEX public.comment_review_parent_idx;
CREATE INDEX comment_review_idx ON public.comment (review_id) WHERE review_id IS NOT NULL;
CREATE INDEX comment_parent_idx ON public.comment (parent_comment_id) WHERE parent_comment_id IS NOT NULL;
