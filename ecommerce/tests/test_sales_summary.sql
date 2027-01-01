-- Checks against the supplied ecommerce seed data. The role check rolls back its change.
DO $test$
DECLARE
    admin_id integer := (SELECT id FROM public.member WHERE username = 'admin');
    customer_id integer := (SELECT id FROM public.member WHERE username = 'johnsmith');
    denied_actor_id integer;
    report jsonb;
    group_order_ids integer[];
    bad_option record;
BEGIN
    IF admin_id IS NULL OR customer_id IS NULL THEN
        RAISE EXCEPTION 'Expected admin and johnsmith fixture accounts';
    END IF;
    IF to_regprocedure('public.get_sale_order_summary(date,date,text,text,text,text,text)') IS NOT NULL THEN
        RAISE EXCEPTION 'The old summary signature is still installed';
    END IF;
    BEGIN
        UPDATE public.member
        SET role = (SELECT role FROM public.member WHERE id = customer_id)
        WHERE id = admin_id;
        PERFORM public.get_sale_order_summary(admin_id);
        RAISE EXCEPTION 'The summary accepted a member whose admin role was removed';
    EXCEPTION WHEN insufficient_privilege THEN
        -- The exception rolls back the role change before the next check.
        RAISE NOTICE 'Summary rejected the same account after its admin role was removed';
    END;
    FOREACH denied_actor_id IN ARRAY ARRAY[customer_id, NULL, 0] LOOP
        BEGIN
            PERFORM public.get_sale_order_summary(denied_actor_id);
            RAISE EXCEPTION 'The summary accepted an unauthorized member: %', denied_actor_id;
        EXCEPTION WHEN insufficient_privilege THEN
            NULL;
        END;
    END LOOP;
    RAISE NOTICE 'Summary rejected a customer, missing member ID, and unknown member';

    report := public.get_sale_order_summary(admin_id);
    IF NOT (report->'metrics' @> '{
        "item_row_count": 46, "order_count": 23, "customer_count": 13,
        "units": 76, "item_value": 2499.40, "completed_order_count": 23,
        "completed_item_value": 2499.40, "avg_completed_order_value": 108.67
    }'::jsonb) OR jsonb_array_length(report->'groups') <> 13 THEN
        RAISE EXCEPTION 'Completed baseline did not reconcile: %', report->'metrics';
    END IF;
    RAISE NOTICE 'Completed baseline: 23 orders, 76 units, S$2,499.40';

    report := public.get_sale_order_summary(admin_id, p_status => NULL);
    IF NOT (report->'metrics' @> '{
        "item_row_count": 51, "order_count": 28, "customer_count": 13,
        "units": 82, "item_value": 2653.80, "completed_order_count": 23,
        "completed_item_value": 2499.40, "avg_completed_order_value": 108.67,
        "avg_order_value": 89.26
    }'::jsonb) THEN
        RAISE EXCEPTION 'All-status baseline mixed up matching and completed orders: %', report->'metrics';
    END IF;
    RAISE NOTICE 'All statuses: 28 matching orders, 23 completed orders, completed average S$108.67';
    IF (SELECT count(*) FROM public.sale_order) <> 31 OR (
        SELECT array_agg(o.id ORDER BY o.id)
        FROM public.sale_order AS o
        WHERE NOT EXISTS (SELECT 1 FROM public.sale_order_item AS i WHERE i.sale_order_id = o.id)
    ) IS DISTINCT FROM ARRAY[29, 30, 31] THEN
        RAISE EXCEPTION 'Expected 31 stored orders, with no items on orders 29, 30 and 31';
    END IF;
    RAISE NOTICE '31 stored orders reconcile to 28 orders with items; orders 29, 30 and 31 have none';

    report := public.get_sale_order_summary(
        admin_id, '2025-01-01', '2025-01-10', p_status => NULL,
        p_group_by => 'product', p_sort_by => 'total_amount'
    );
    IF NOT (report->'metrics' @> '{
        "item_row_count": 4, "order_count": 2, "customer_count": 2,
        "units": 7, "item_value": 156.30, "avg_completed_order_value": 78.15
    }'::jsonb) OR jsonb_array_length(report->'groups') <> 4 THEN
        RAISE EXCEPTION 'January result or grouping did not reconcile: %', report;
    END IF;
    IF (report#>>'{groups,0,item_value}')::numeric IS DISTINCT FROM 44.70 THEN
        RAISE EXCEPTION 'Product groups were not sorted by value';
    END IF;
    RAISE NOTICE '1-10 January: four product groups across two distinct orders, 7 units, S$156.30';

    report := public.get_sale_order_summary(
        admin_id, '2025-01-01', '2025-01-10', p_group_by => 'none', p_sort_by => 'total_amount'
    );
    IF report->'groups' IS DISTINCT FROM '[]'::jsonb
        OR jsonb_array_length(report->'rows') <> 4
        OR NOT (report->'rows'->0 @> '{
            "customer_name": "janetaylor", "product_name": "HydroMax Kids 300ml",
            "total_amount": 44.70, "status": "COMPLETED"
        }'::jsonb) THEN
        RAISE EXCEPTION 'The starter results table did not receive one row per sorted order item';
    END IF;

    report := public.get_sale_order_summary(
        admin_id, p_start_date => '2025-01-01', p_end_date => '2025-01-10',
        p_group_by => 'none', p_sort_by => 'customer_name'
    );
    IF (report#>>'{rows,0,customer_name}') IS DISTINCT FROM 'janetaylor'
        OR (report#>>'{rows,3,customer_name}') IS DISTINCT FROM 'johnsmith' THEN
        RAISE EXCEPTION 'The starter customer-name sort did not order the detailed rows';
    END IF;

    report := public.get_sale_order_summary(
        admin_id, p_status => NULL, p_group_by => 'none', p_sort_by => 'status'
    );
    IF (report#>>'{rows,0,status}') IS DISTINCT FROM 'CANCELLED'
        OR (report#>>'{rows,50,status}') IS DISTINCT FROM 'PACKING' THEN
        RAISE EXCEPTION 'The starter status sort did not order the detailed rows';
    END IF;

    report := public.get_sale_order_summary(admin_id, p_group_by => 'product', p_sort_by => 'order_count');
    IF (report#>>'{rows,0,product_name}') IS DISTINCT FROM (report#>>'{groups,0,group_name}')
        OR EXISTS (
            SELECT 1
            FROM jsonb_array_elements(report->'rows') WITH ORDINALITY AS rows(item, position)
            GROUP BY item->>'product_name'
            HAVING MAX(position) - MIN(position) + 1 <> COUNT(*)
        ) THEN
        RAISE EXCEPTION 'Grouping did not keep the detailed product rows together';
    END IF;

    report := public.get_sale_order_summary(
        admin_id, '2025-01-01', '2025-03-01', 'M', 'Classic Bottle', 'COMPLETED', 'product', 'order_count'
    );
    IF NOT (report->'metrics' @> '{
        "item_row_count": 2, "order_count": 2, "units": 5,
        "item_value": 94.50, "avg_completed_order_value": 47.25
    }'::jsonb) OR (report#>>'{groups,0,group_name}') IS NULL THEN
        RAISE EXCEPTION 'Combined filters or inclusive end date did not reconcile: %', report;
    END IF;
    RAISE NOTICE 'Combined dates, gender, category and status: 2 orders, 5 units, S$94.50';

    report := public.get_sale_order_summary(
        admin_id, '2025-01-05', '2025-01-05', p_group_by => 'product', p_sort_by => 'order_count'
    );
    SELECT array_agg((item->>'group_id')::integer ORDER BY ordinality)
    INTO group_order_ids
    FROM jsonb_array_elements(report->'groups') WITH ORDINALITY AS groups(item, ordinality);
    IF group_order_ids IS DISTINCT FROM ARRAY[1, 5] THEN
        RAISE EXCEPTION 'Same-day filter or stable order-count tie break failed: %', group_order_ids;
    END IF;

    report := public.get_sale_order_summary(admin_id, '2025-01-01', '2025-01-10');
    IF (report#>>'{groups,0,group_name}') IS DISTINCT FROM 'janetaylor' THEN
        RAISE EXCEPTION 'Member groups were not sorted by latest order';
    END IF;
    report := public.get_sale_order_summary(
        admin_id, '2025-01-01', '2025-01-10', p_sort_by => 'name'
    );
    IF (report#>>'{groups,0,group_name}') IS DISTINCT FROM 'janetaylor' THEN
        RAISE EXCEPTION 'Member groups were not sorted by name';
    END IF;

    report := public.get_sale_order_summary(admin_id, p_status => 'PACKING');
    IF NOT (report->'metrics' @> '{
        "order_count": 3, "completed_order_count": 0,
        "completed_item_value": 0, "avg_completed_order_value": null
    }'::jsonb) THEN
        RAISE EXCEPTION 'Packing orders contributed to completed value: %', report->'metrics';
    END IF;

    report := public.get_sale_order_summary(admin_id, p_start_date => '2099-01-01');
    IF report->'groups' IS DISTINCT FROM '[]'::jsonb OR report->'rows' IS DISTINCT FROM '[]'::jsonb
        OR NOT (report->'metrics' @> '{
        "item_row_count": 0, "order_count": 0, "customer_count": 0,
        "units": 0, "item_value": 0, "avg_completed_order_value": null
    }'::jsonb) THEN
        RAISE EXCEPTION 'Unexpected empty result: %', report;
    END IF;

    FOR bad_option IN
        SELECT * FROM (VALUES
            ('Reversed dates', DATE '2025-01-02', DATE '2025-01-01', 'M', 'COMPLETED', 'member', 'name'),
            ('Unsupported gender', NULL, NULL, 'invalid', 'COMPLETED', 'member', 'name'),
            ('Unsupported status', NULL, NULL, 'M', 'invalid', 'member', 'name'),
            ('Unsupported grouping', NULL, NULL, 'M', 'COMPLETED', 'invalid', 'name'),
            ('Unsupported sort', NULL, NULL, 'M', 'COMPLETED', 'member', 'invalid')
        ) AS cases (label, start_date, end_date, gender, status, grouping, sort)
    LOOP
        BEGIN
            PERFORM public.get_sale_order_summary(
                admin_id, bad_option.start_date, bad_option.end_date, bad_option.gender, NULL,
                bad_option.status, bad_option.grouping, bad_option.sort
            );
            RAISE EXCEPTION '% was accepted', bad_option.label;
        EXCEPTION WHEN invalid_parameter_value THEN
            RAISE NOTICE '% rejected', bad_option.label;
        END;
    END LOOP;
    RAISE NOTICE 'Passed matching and completed metrics, inclusive dates, grouping, sorting and empty results';
END;
$test$;
