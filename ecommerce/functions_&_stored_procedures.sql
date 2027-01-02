--
-- PostgreSQL database dump
--

\restrict zFo3S04eoedblWO9JZc1vfhRPlG8ekx3zL2Sh4CusdIb87Sda5HtSZt0CNTfq0P

-- Dumped from database version 18.3
-- Dumped by pg_dump version 18.3

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: comment; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.comment (
    id integer NOT NULL,
    review_id integer,
    member_id integer NOT NULL,
    parent_comment_id integer,
    comment_text text,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    deleted_at timestamp with time zone,
    CONSTRAINT comment_parent_not_self CHECK ((parent_comment_id <> id)),
    CONSTRAINT comment_review_or_parent CHECK (((review_id IS NULL) <> (parent_comment_id IS NULL))),
    CONSTRAINT comment_text_matches_state CHECK ((((deleted_at IS NULL) AND (comment_text IS NOT NULL) AND (comment_text ~ '[^[:space:]]'::text)) OR ((deleted_at IS NOT NULL) AND (comment_text IS NULL))))
);


--
-- Name: create_comment(integer, integer, text, integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.create_comment(p_member_id integer, p_review_id integer, p_comment_text text, p_parent_comment_id integer DEFAULT NULL::integer) RETURNS public.comment
    LANGUAGE plpgsql
    AS $$
DECLARE
    review_author_id integer;
    parent_author_id integer;
    created_comment public.comment;
BEGIN
    IF NOT EXISTS (SELECT 1 FROM public.member WHERE id = p_member_id) THEN
        RAISE EXCEPTION 'Member does not exist.' USING ERRCODE = '22023';
    END IF;
    IF p_comment_text IS NULL OR p_comment_text !~ '[^[:space:]]' THEN
        RAISE EXCEPTION 'Comment text is required.' USING ERRCODE = '22023';
    END IF;

    SELECT member_id INTO review_author_id
    FROM public.review
    WHERE id = p_review_id
    FOR KEY SHARE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Review does not exist.' USING ERRCODE = 'P0002';
    END IF;

    IF p_parent_comment_id IS NULL THEN
        IF review_author_id = p_member_id THEN
            RAISE EXCEPTION 'You can reply to comments on your review, but cannot start a thread.'
                USING ERRCODE = '42501';
        END IF;
    ELSE
        -- Hold the parent against soft deletion until the reply is inserted.
        SELECT member_id INTO parent_author_id
        FROM public.comment
        WHERE id = p_parent_comment_id AND deleted_at IS NULL
        FOR SHARE;
        IF NOT FOUND THEN
            RAISE EXCEPTION 'Choose an active comment on this review to reply to.'
                USING ERRCODE = 'P0002';
        END IF;
        -- Only the root stores the review ID. Check the requested review against that root.
        IF NOT EXISTS (
            WITH RECURSIVE ancestors AS (
                SELECT id, review_id, parent_comment_id
                FROM public.comment
                WHERE id = p_parent_comment_id

                UNION

                SELECT parent.id, parent.review_id, parent.parent_comment_id
                FROM ancestors AS child
                JOIN public.comment AS parent ON parent.id = child.parent_comment_id
            )
            SELECT 1 FROM ancestors WHERE review_id = p_review_id
        ) THEN
            RAISE EXCEPTION 'Choose an active comment on this review to reply to.'
                USING ERRCODE = 'P0002';
        END IF;
        IF parent_author_id = p_member_id THEN
            RAISE EXCEPTION 'You can only reply to a comment written by another member.'
                USING ERRCODE = '42501';
        END IF;
    END IF;

    INSERT INTO public.comment (review_id, member_id, parent_comment_id, comment_text)
    VALUES (
        CASE WHEN p_parent_comment_id IS NULL THEN p_review_id END,
        p_member_id, p_parent_comment_id, btrim(p_comment_text)
    )
    RETURNING * INTO created_comment;

    RETURN created_comment;
END;
$$;


--
-- Name: review; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.review (
    id integer NOT NULL,
    member_id integer NOT NULL,
    product_id integer NOT NULL,
    rating smallint NOT NULL,
    review_text text NOT NULL,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    CONSTRAINT review_rating_range CHECK (((rating >= 1) AND (rating <= 5))),
    CONSTRAINT review_text_not_blank CHECK ((review_text ~ '[^[:space:]]'::text))
);


--
-- Name: create_review(integer, integer, integer, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.create_review(p_member_id integer, p_product_id integer, p_rating integer, p_review_text text) RETURNS public.review
    LANGUAGE plpgsql
    AS $$
DECLARE
    created_review public.review;
BEGIN
    IF NOT EXISTS (SELECT 1 FROM public.member WHERE id = p_member_id) THEN
        RAISE EXCEPTION 'Member does not exist.' USING ERRCODE = '22023';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM public.product WHERE id = p_product_id) THEN
        RAISE EXCEPTION 'Product does not exist.' USING ERRCODE = 'P0002';
    END IF;
    IF p_rating IS NULL OR p_rating NOT BETWEEN 1 AND 5 THEN
        RAISE EXCEPTION 'Rating must be an integer from 1 to 5.' USING ERRCODE = '22023';
    END IF;
    IF p_review_text IS NULL OR p_review_text !~ '[^[:space:]]' THEN
        RAISE EXCEPTION 'Review text is required.' USING ERRCODE = '22023';
    END IF;
    IF NOT EXISTS (
        SELECT 1
        FROM public.sale_order AS orders
        JOIN public.sale_order_item AS items ON items.sale_order_id = orders.id
        WHERE orders.member_id = p_member_id
          AND orders.status = 'COMPLETED'
          AND items.product_id = p_product_id
    ) THEN
        RAISE EXCEPTION 'You can only review a product from your completed orders.'
            USING ERRCODE = '42501';
    END IF;

    INSERT INTO public.review (member_id, product_id, rating, review_text)
    VALUES (p_member_id, p_product_id, p_rating, btrim(p_review_text))
    ON CONFLICT ON CONSTRAINT review_member_product_key DO NOTHING
    RETURNING * INTO created_review;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'You already reviewed this product. Edit your existing review.'
            USING ERRCODE = '23505';
    END IF;
    RETURN created_review;
END;
$$;


--
-- Name: delete_comment(integer, integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.delete_comment(p_member_id integer, p_comment_id integer) RETURNS integer
    LANGUAGE plpgsql
    AS $$
DECLARE
    deleted_comment_id integer;
BEGIN
    UPDATE public.comment
    SET comment_text = NULL,
        deleted_at = clock_timestamp()
    WHERE id = p_comment_id AND member_id = p_member_id AND deleted_at IS NULL
    RETURNING id INTO deleted_comment_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'No active comment was found for your account.'
            USING ERRCODE = 'P0002';
    END IF;
    RETURN deleted_comment_id;
END;
$$;


--
-- Name: delete_review(integer, integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.delete_review(p_member_id integer, p_review_id integer) RETURNS integer
    LANGUAGE plpgsql
    AS $$
DECLARE
    deleted_review_id integer;
BEGIN
    DELETE FROM public.review
    WHERE id = p_review_id AND member_id = p_member_id
    RETURNING id INTO deleted_review_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'No matching review was found for your account.'
            USING ERRCODE = 'P0002';
    END IF;
    RETURN deleted_review_id;
END;
$$;


--
-- Name: get_comments(integer, integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.get_comments(p_member_id integer, p_review_id integer) RETURNS TABLE(id integer, parent_comment_id integer, member_id integer, member_username character varying, comment_text text, created_at timestamp with time zone, is_deleted boolean, depth integer)
    LANGUAGE plpgsql STABLE
    AS $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM public.member AS m WHERE m.id = p_member_id) THEN
        RAISE EXCEPTION 'Member does not exist.' USING ERRCODE = '22023';
    END IF;

    IF NOT EXISTS (SELECT 1 FROM public.review AS r WHERE r.id = p_review_id) THEN
        RAISE EXCEPTION 'Review does not exist.' USING ERRCODE = 'P0002';
    END IF;

    RETURN QUERY
    WITH RECURSIVE thread AS (
        SELECT c.id, c.parent_comment_id, c.deleted_at, ARRAY[c.id] AS path
        FROM public.comment AS c
        WHERE c.review_id = p_review_id

        UNION ALL

        SELECT child.id, child.parent_comment_id, child.deleted_at, thread.path || child.id
        FROM thread
        JOIN public.comment AS child ON child.parent_comment_id = thread.id
    ), visible_comments AS (
        SELECT thread.id, thread.parent_comment_id
        FROM thread
        WHERE thread.deleted_at IS NULL

        UNION

        -- Keep a deleted parent only if it leads to a visible reply.
        SELECT parent.id, parent.parent_comment_id
        FROM visible_comments AS child
        JOIN public.comment AS parent ON parent.id = child.parent_comment_id
        WHERE parent.deleted_at IS NOT NULL
    )
    SELECT c.id, c.parent_comment_id, m.id, m.username,
           CASE WHEN c.deleted_at IS NULL THEN c.comment_text ELSE 'Comment deleted' END,
           c.created_at, c.deleted_at IS NOT NULL, cardinality(thread.path) - 1
    FROM thread
    JOIN visible_comments AS visible ON visible.id = thread.id
    JOIN public.comment AS c ON c.id = thread.id
    LEFT JOIN public.member AS m ON m.id = c.member_id AND c.deleted_at IS NULL
    ORDER BY thread.path;
END;
$$;


--
-- Name: get_reviews(integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.get_reviews(p_member_id integer) RETURNS TABLE(id integer, product_id integer, product_name character varying, rating smallint, review_text text, created_at timestamp with time zone, updated_at timestamp with time zone)
    LANGUAGE plpgsql STABLE
    AS $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM public.member AS m WHERE m.id = p_member_id) THEN
        RAISE EXCEPTION 'Member does not exist.' USING ERRCODE = '22023';
    END IF;

    RETURN QUERY
    SELECT r.id, r.product_id, p.name, r.rating, r.review_text, r.created_at, r.updated_at
    FROM public.review AS r
    JOIN public.product AS p ON p.id = r.product_id
    WHERE r.member_id = p_member_id
    ORDER BY r.updated_at DESC, r.id DESC;
END;
$$;


--
-- Name: get_sale_order_summary(integer, date, date, text, text, text, text, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.get_sale_order_summary(p_actor_id integer, p_start_date date DEFAULT NULL::date, p_end_date date DEFAULT NULL::date, p_gender text DEFAULT NULL::text, p_product_type text DEFAULT NULL::text, p_status text DEFAULT 'COMPLETED'::text, p_group_by text DEFAULT 'member'::text, p_sort_by text DEFAULT 'order_date'::text) RETURNS jsonb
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


--
-- Name: update_review(integer, integer, integer, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.update_review(p_member_id integer, p_review_id integer, p_rating integer, p_review_text text) RETURNS public.review
    LANGUAGE plpgsql
    AS $$
DECLARE
    updated_review public.review;
BEGIN
    IF p_rating IS NULL OR p_rating NOT BETWEEN 1 AND 5 THEN
        RAISE EXCEPTION 'Rating must be an integer from 1 to 5.' USING ERRCODE = '22023';
    END IF;
    IF p_review_text IS NULL OR p_review_text !~ '[^[:space:]]' THEN
        RAISE EXCEPTION 'Review text is required.' USING ERRCODE = '22023';
    END IF;

    UPDATE public.review
    SET rating = p_rating,
        review_text = btrim(p_review_text),
        updated_at = clock_timestamp()
    WHERE id = p_review_id AND member_id = p_member_id
    RETURNING * INTO updated_review;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'No matching review was found for your account.'
            USING ERRCODE = 'P0002';
    END IF;
    RETURN updated_review;
END;
$$;


--
-- Name: comment_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.comment ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.comment_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: member; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.member (
    id integer NOT NULL,
    username character varying(50) NOT NULL,
    email character varying(50) NOT NULL,
    dob date NOT NULL,
    password character varying(255) NOT NULL,
    role integer NOT NULL,
    gender character(1) NOT NULL
);


--
-- Name: member_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.member_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: member_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.member_id_seq OWNED BY public.member.id;


--
-- Name: member_role; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.member_role (
    id integer NOT NULL,
    name character varying(25)
);


--
-- Name: member_role_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.member_role_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: member_role_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.member_role_id_seq OWNED BY public.member_role.id;


--
-- Name: product; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.product (
    id integer NOT NULL,
    name character varying(255),
    description text,
    unit_price numeric NOT NULL,
    stock_quantity numeric DEFAULT 0 NOT NULL,
    country character varying(100),
    product_type character varying(50),
    image_url character varying(255) DEFAULT '/images/product.png'::character varying,
    manufactured_on timestamp without time zone
);


--
-- Name: product_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.product_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: product_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.product_id_seq OWNED BY public.product.id;


--
-- Name: review_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.review ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.review_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: sale_order; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.sale_order (
    id integer NOT NULL,
    member_id integer,
    order_datetime timestamp without time zone NOT NULL,
    status character varying(10)
);


--
-- Name: sale_order_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.sale_order_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: sale_order_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.sale_order_id_seq OWNED BY public.sale_order.id;


--
-- Name: sale_order_item; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.sale_order_item (
    id integer NOT NULL,
    sale_order_id integer NOT NULL,
    product_id integer NOT NULL,
    quantity numeric NOT NULL
);


--
-- Name: sale_order_item_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.sale_order_item_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: sale_order_item_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.sale_order_item_id_seq OWNED BY public.sale_order_item.id;


--
-- Name: member id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.member ALTER COLUMN id SET DEFAULT nextval('public.member_id_seq'::regclass);


--
-- Name: member_role id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.member_role ALTER COLUMN id SET DEFAULT nextval('public.member_role_id_seq'::regclass);


--
-- Name: product id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.product ALTER COLUMN id SET DEFAULT nextval('public.product_id_seq'::regclass);


--
-- Name: sale_order id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sale_order ALTER COLUMN id SET DEFAULT nextval('public.sale_order_id_seq'::regclass);


--
-- Name: sale_order_item id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sale_order_item ALTER COLUMN id SET DEFAULT nextval('public.sale_order_item_id_seq'::regclass);


--
-- Name: comment comment_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.comment
    ADD CONSTRAINT comment_pkey PRIMARY KEY (id);


--
-- Name: member member_email_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.member
    ADD CONSTRAINT member_email_key UNIQUE (email);


--
-- Name: member member_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.member
    ADD CONSTRAINT member_pkey PRIMARY KEY (id);


--
-- Name: member_role member_role_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.member_role
    ADD CONSTRAINT member_role_pkey PRIMARY KEY (id);


--
-- Name: member member_username_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.member
    ADD CONSTRAINT member_username_key UNIQUE (username);


--
-- Name: product product_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.product
    ADD CONSTRAINT product_pkey PRIMARY KEY (id);


--
-- Name: review review_member_product_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.review
    ADD CONSTRAINT review_member_product_key UNIQUE (member_id, product_id);


--
-- Name: review review_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.review
    ADD CONSTRAINT review_pkey PRIMARY KEY (id);


--
-- Name: sale_order_item sale_order_item_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sale_order_item
    ADD CONSTRAINT sale_order_item_pkey PRIMARY KEY (id);


--
-- Name: sale_order sale_order_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sale_order
    ADD CONSTRAINT sale_order_pkey PRIMARY KEY (id);


--
-- Name: comment_parent_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX comment_parent_idx ON public.comment USING btree (parent_comment_id) WHERE (parent_comment_id IS NOT NULL);


--
-- Name: comment_review_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX comment_review_idx ON public.comment USING btree (review_id) WHERE (review_id IS NOT NULL);


--
-- Name: review_product_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX review_product_idx ON public.review USING btree (product_id);


--
-- Name: comment comment_member_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.comment
    ADD CONSTRAINT comment_member_id_fkey FOREIGN KEY (member_id) REFERENCES public.member(id);


--
-- Name: comment comment_parent_comment_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.comment
    ADD CONSTRAINT comment_parent_comment_id_fkey FOREIGN KEY (parent_comment_id) REFERENCES public.comment(id) ON DELETE CASCADE;


--
-- Name: comment comment_review_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.comment
    ADD CONSTRAINT comment_review_id_fkey FOREIGN KEY (review_id) REFERENCES public.review(id) ON DELETE CASCADE;


--
-- Name: member fk_member_role_id; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.member
    ADD CONSTRAINT fk_member_role_id FOREIGN KEY (role) REFERENCES public.member_role(id);


--
-- Name: sale_order_item fk_sale_order_item_product; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sale_order_item
    ADD CONSTRAINT fk_sale_order_item_product FOREIGN KEY (product_id) REFERENCES public.product(id);


--
-- Name: sale_order_item fk_sale_order_item_sale_order; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sale_order_item
    ADD CONSTRAINT fk_sale_order_item_sale_order FOREIGN KEY (sale_order_id) REFERENCES public.sale_order(id);


--
-- Name: sale_order fk_sale_order_member; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sale_order
    ADD CONSTRAINT fk_sale_order_member FOREIGN KEY (member_id) REFERENCES public.member(id);


--
-- Name: review review_member_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.review
    ADD CONSTRAINT review_member_id_fkey FOREIGN KEY (member_id) REFERENCES public.member(id);


--
-- Name: review review_product_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.review
    ADD CONSTRAINT review_product_id_fkey FOREIGN KEY (product_id) REFERENCES public.product(id);


--
-- PostgreSQL database dump complete
--

\unrestrict zFo3S04eoedblWO9JZc1vfhRPlG8ekx3zL2Sh4CusdIb87Sda5HtSZt0CNTfq0P
