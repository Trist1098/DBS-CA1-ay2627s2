DROP FUNCTION IF EXISTS public.get_sale_order_summary(date, date, text, text, text, text, text);

CREATE OR REPLACE FUNCTION public.get_sale_order_summary(
    p_actor_id integer,
    p_start_date date DEFAULT NULL,
    p_end_date date DEFAULT NULL,
    p_gender text DEFAULT NULL,
    p_product_type text DEFAULT NULL,
    p_status text DEFAULT 'COMPLETED',
    p_group_by text DEFAULT 'member',
    p_sort_by text DEFAULT 'order_date'
) RETURNS jsonb
LANGUAGE plpgsql STABLE
AS $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM public.member AS actor
        JOIN public.member_role AS role ON role.id = actor.role
        WHERE actor.id = p_actor_id AND role.name = 'ADMIN'
    ) THEN
        RAISE EXCEPTION 'Access denied. Admins only.' USING ERRCODE = '42501';
    END IF;

    IF p_start_date > p_end_date THEN
        RAISE EXCEPTION 'Start date must be on or before end date.' USING ERRCODE = '22023';
    END IF;
    IF p_gender NOT IN ('M', 'F') THEN
        RAISE EXCEPTION 'Choose Male, Female, or All Genders.' USING ERRCODE = '22023';
    END IF;
    IF p_status NOT IN ('COMPLETED', 'PACKING', 'CANCELLED') THEN
        RAISE EXCEPTION 'Choose Completed, Packing, Cancelled, or All Statuses.' USING ERRCODE = '22023';
    END IF;
    IF p_group_by IS NULL OR p_group_by NOT IN ('none', 'member', 'product') THEN
        RAISE EXCEPTION 'Group by member or product, or leave grouping off.' USING ERRCODE = '22023';
    END IF;
    IF p_sort_by IS NULL OR p_sort_by NOT IN (
        'order_date', 'total_amount', 'customer_name', 'status', 'order_count', 'name'
    ) THEN
        RAISE EXCEPTION 'Choose a supported sort option.' USING ERRCODE = '22023';
    END IF;

    RETURN (
        WITH matching_items AS (
            SELECT
                CASE p_group_by WHEN 'member' THEN m.id WHEN 'product' THEN p.id END AS group_id,
                CASE p_group_by WHEN 'member' THEN m.username
                    WHEN 'product' THEN COALESCE(p.name, 'Product #' || p.id) END AS group_name,
                m.id AS member_id,
                m.username AS customer_name,
                m.gender,
                orders.id AS order_id,
                orders.order_datetime,
                orders.status,
                items.id AS item_id,
                items.quantity,
                p.name AS product_name,
                p.product_type,
                p.unit_price,
                items.quantity * p.unit_price AS item_value
            FROM public.member AS m
            JOIN public.sale_order AS orders ON orders.member_id = m.id
            JOIN public.sale_order_item AS items ON items.sale_order_id = orders.id
            JOIN public.product AS p ON p.id = items.product_id
            WHERE (p_start_date IS NULL OR orders.order_datetime >= p_start_date)
              AND (p_end_date IS NULL OR orders.order_datetime < p_end_date + INTERVAL '1 day')
              AND (p_gender IS NULL OR m.gender = p_gender)
              AND (p_product_type IS NULL OR p.product_type = p_product_type)
              AND (p_status IS NULL OR orders.status = p_status)
        ),
        summary AS (
            SELECT
                group_id,
                group_name,
                GROUPING(group_id) AS is_total,
                MIN(lower(customer_name)) AS first_customer,
                MIN(status) AS first_status,
                COUNT(*) AS item_row_count,
                COUNT(DISTINCT order_id) AS order_count,
                COUNT(DISTINCT member_id) AS customer_count,
                COALESCE(SUM(quantity), 0) AS units,
                COALESCE(SUM(item_value), 0) AS item_value,
                COUNT(DISTINCT order_id) FILTER (WHERE status = 'COMPLETED') AS completed_order_count,
                COALESCE(SUM(item_value) FILTER (WHERE status = 'COMPLETED'), 0) AS completed_item_value,
                MAX(order_datetime) AS latest_order_at
            FROM matching_items
            GROUP BY GROUPING SETS ((group_id, group_name), ())
        ),
        with_average AS (
            SELECT summary.*,
                   COALESCE(ROUND(completed_item_value / NULLIF(order_count, 0), 2), 0)
                       AS avg_order_value,
                   ROUND(completed_item_value / NULLIF(completed_order_count, 0), 2)
                       AS avg_completed_order_value
            FROM summary
        ),
        ranked_groups AS (
            SELECT with_average.*, ROW_NUMBER() OVER (ORDER BY
                CASE WHEN p_sort_by = 'order_date' THEN latest_order_at END DESC,
                CASE WHEN p_sort_by = 'total_amount' THEN item_value END DESC,
                CASE WHEN p_sort_by = 'customer_name' THEN first_customer END,
                CASE WHEN p_sort_by = 'status' THEN first_status END,
                CASE WHEN p_sort_by = 'order_count' THEN order_count END DESC,
                CASE WHEN p_sort_by = 'name' THEN lower(group_name) END,
                group_id
            ) AS position
            FROM with_average
            WHERE is_total = 0 AND p_group_by <> 'none'
        )
        SELECT jsonb_build_object(
            'group_by', p_group_by,
            'metrics', (
                SELECT to_jsonb(totals) - ARRAY['group_id', 'group_name', 'is_total', 'first_customer', 'first_status']
                FROM with_average AS totals
                WHERE totals.is_total = 1
            ),
            'groups', COALESCE((
                SELECT jsonb_agg(
                    to_jsonb(g) - ARRAY['is_total', 'first_customer', 'first_status', 'position']
                    ORDER BY g.position
                )
                FROM ranked_groups AS g
            ), '[]'::jsonb),
            'rows', COALESCE((
                SELECT jsonb_agg(jsonb_build_object(
                    'order_id', i.order_id,
                    'order_datetime', i.order_datetime,
                    'customer_name', i.customer_name,
                    'gender', i.gender,
                    'product_name', i.product_name,
                    'product_type', i.product_type,
                    'quantity', i.quantity,
                    'unit_price', i.unit_price,
                    'total_amount', i.item_value,
                    'status', i.status
                ) ORDER BY
                    g.position,
                    CASE WHEN p_sort_by = 'total_amount' THEN i.item_value END DESC,
                    CASE WHEN p_sort_by = 'customer_name' THEN lower(i.customer_name) END,
                    CASE WHEN p_sort_by = 'status' THEN i.status END,
                    i.order_datetime DESC, i.order_id DESC, i.item_id
                )
                FROM matching_items AS i
                LEFT JOIN ranked_groups AS g ON g.group_id = i.group_id
            ), '[]'::jsonb)
        )
    );
END;
$$;
