-- Run on a fresh course restore. The fixture is rolled back.
BEGIN;

DO $test$
DECLARE
    john integer := (SELECT id FROM public.member WHERE username = 'johnsmith');
    jane integer := (SELECT id FROM public.member WHERE username = 'janetaylor');
    mike integer := (SELECT id FROM public.member WHERE username = 'mikewong');
    test_review integer;
    deep_root integer;
    parent integer;
    branch_root integer;
    expected_chain integer[];
    actual_chain integer[];
    returned_comments bigint;
    max_depth integer;
    redacted_parents bigint;
BEGIN
    SELECT id INTO STRICT test_review
    FROM public.create_review(john, 1, 5, 'Depth and width test');
    SELECT id INTO STRICT deep_root
    FROM public.create_comment(jane, test_review, 'Depth 0');

    parent := deep_root;
    expected_chain := ARRAY[deep_root];
    FOR level IN 1..39 LOOP
        SELECT id INTO STRICT parent
        FROM public.create_comment(
            CASE WHEN level % 2 = 1 THEN john ELSE jane END,
            test_review, 'Depth ' || level, parent
        );
        expected_chain := array_append(expected_chain, parent);
    END LOOP;

    FOR branch IN 1..96 LOOP
        SELECT id INTO STRICT branch_root
        FROM public.create_comment(jane, test_review, 'Root ' || branch);
        FOR reply IN 1..9 LOOP
            PERFORM public.create_comment(john, test_review, 'Reply ' || reply, branch_root);
        END LOOP;
    END LOOP;

    BEGIN
        PERFORM public.delete_comment(mike, deep_root);
        RAISE EXCEPTION 'A non-owner deleted the root';
    EXCEPTION WHEN no_data_found THEN
        NULL;
    END;

    PERFORM public.delete_comment(jane, deep_root);

    SELECT count(*), max(depth),
           count(*) FILTER (
               WHERE id = deep_root AND is_deleted AND member_id IS NULL
                 AND member_username IS NULL AND comment_text = 'Comment deleted'
           ),
           array_agg(id ORDER BY ordinality) FILTER (WHERE ordinality <= 40)
    INTO returned_comments, max_depth, redacted_parents, actual_chain
    FROM public.get_comments(mike, test_review) WITH ORDINALITY;

    IF returned_comments <> 1000 OR max_depth <> 39 OR redacted_parents <> 1
        OR actual_chain IS DISTINCT FROM expected_chain THEN
        RAISE EXCEPTION 'Unexpected comment count, nesting, placeholder or order';
    END IF;
    RAISE NOTICE 'A deleted root retained all 39 descendants in order among 1,000 comments';
END;
$test$;

EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM public.get_comments(
    (SELECT id FROM public.member WHERE username = 'mikewong'),
    (SELECT id FROM public.review WHERE review_text = 'Depth and width test')
);

ROLLBACK;
