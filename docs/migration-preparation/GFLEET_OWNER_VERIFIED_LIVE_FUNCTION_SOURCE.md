# Owner-supplied live booking function source capture

**Status:** evidence only; not an executable migration. Do not apply function definitions from this document directly.

**Provenance:** extracted from the user-supplied schema-only export restore copy gfleet-disposable-restore-ready.sql (the copy identifies itself as generated from a schema-only export and targets disposable project nizsdtcedfzxkbllipzl). The staging owner separately confirms these captured definitions represent operational staging. Owner-reported catalog metadata says both functions are owned by postgres and use SECURITY DEFINER; the exported gfleet_core_role declaration also shows SQL, STABLE, and an empty search path.

The live transition body differs from the older tracked migration. This capture records its early-pickup rejection, vehicle availability/status checks and updates, actual pickup/return timestamps in the response, and existing booking authorization, row locking, history, and audit behavior.

## private.gfleet_core_role()

```sql
CREATE FUNCTION private.gfleet_core_role() RETURNS text
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO ''
    AS $$
    SELECT lower(u.role::text)
    FROM public."USERS" u
    WHERE u.auth_user_id = (SELECT auth.uid())
      AND u.is_active IS TRUE
    LIMIT 1;
$$;
```

## private.gfleet_booking_transition(text,uuid,text)

```sql
CREATE FUNCTION private.gfleet_booking_transition(p_action text, p_booking_id uuid, p_reason text DEFAULT NULL::text) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    SET row_security TO 'off'
    AS $$
DECLARE
    v_actor uuid;
    v_role text;
    v_vehicle uuid;
    v_vehicle_status public.status;
    v_now timestamp without time zone;
    b public."BOOKINGS"%ROWTYPE;
    v_old text;
    v_new text;
BEGIN
    SELECT profile_id, app_role
    INTO v_actor, v_role
    FROM private.gfleet_booking_actor();

    SELECT vehicle_id
    INTO v_vehicle
    FROM public."BOOKINGS"
    WHERE booking_id = p_booking_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'GFLEET_BOOKING_NOT_FOUND'
            USING ERRCODE = 'P0001';
    END IF;

    SELECT status
    INTO v_vehicle_status
    FROM public."VEHICLE"
    WHERE vehicle_id = v_vehicle
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'GFLEET_VEHICLE_UNAVAILABLE'
            USING ERRCODE = 'P0001';
    END IF;

    SELECT *
    INTO b
    FROM public."BOOKINGS"
    WHERE booking_id = p_booking_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'GFLEET_BOOKING_NOT_FOUND'
            USING ERRCODE = 'P0001';
    END IF;

    v_old := b.booking_status::text;

    -- Authorization
    IF p_action = 'cancel'
       AND v_role = 'customer'
       AND b.customer_id <> v_actor THEN
        RAISE EXCEPTION 'GFLEET_BOOKING_NOT_FOUND'
            USING ERRCODE = 'P0001';
    END IF;

    IF p_action IN ('approve','reject','pickup','return')
       AND v_role NOT IN ('admin','staff') THEN
        RAISE EXCEPTION 'GFLEET_FORBIDDEN'
            USING ERRCODE = 'P0001';
    END IF;

    IF p_action = 'cancel'
       AND v_role NOT IN ('admin','staff','customer') THEN
        RAISE EXCEPTION 'GFLEET_FORBIDDEN'
            USING ERRCODE = 'P0001';
    END IF;

    -- Approval
    IF p_action = 'approve' THEN
        IF v_old <> 'Pending' THEN
            RAISE EXCEPTION 'GFLEET_INVALID_TRANSITION'
                USING ERRCODE = 'P0001';
        END IF;

        IF NOT private.gfleet_vehicle_eligible(
            v_vehicle, b.start_date
        ) THEN
            RAISE EXCEPTION 'GFLEET_VEHICLE_UNAVAILABLE'
                USING ERRCODE = 'P0001';
        END IF;

        IF EXISTS (
            SELECT 1
            FROM public."BOOKINGS" x
            WHERE x.vehicle_id = v_vehicle
              AND x.booking_id <> p_booking_id
              AND x.booking_status IN (
                  'Approved'::public.rental_booking_status,
                  'Active'::public.rental_booking_status
              )
              AND pg_catalog.tsrange(
                  x.start_date, x.end_date, '[)'
              ) && pg_catalog.tsrange(
                  b.start_date, b.end_date, '[)'
              )
        ) THEN
            RAISE EXCEPTION 'GFLEET_VEHICLE_UNAVAILABLE'
                USING ERRCODE = 'P0001';
        END IF;

        v_new := 'Approved';

        UPDATE public."BOOKINGS"
        SET booking_status = 'Approved',
            approved_by = v_actor,
            approved_at = pg_catalog.transaction_timestamp()
        WHERE booking_id = p_booking_id
        RETURNING * INTO b;

    -- Rejection
    ELSIF p_action = 'reject' THEN
        IF v_old <> 'Pending' THEN
            RAISE EXCEPTION 'GFLEET_INVALID_TRANSITION'
                USING ERRCODE = 'P0001';
        END IF;

        IF p_reason IS NULL
           OR pg_catalog.length(pg_catalog.btrim(p_reason)) = 0
           OR pg_catalog.length(p_reason) > 1000 THEN
            RAISE EXCEPTION 'GFLEET_INVALID_REASON'
                USING ERRCODE = 'P0001';
        END IF;

        v_new := 'Cancelled';

        UPDATE public."BOOKINGS"
        SET booking_status = 'Cancelled',
            rejection_reason = p_reason
        WHERE booking_id = p_booking_id
        RETURNING * INTO b;

    -- Cancellation
    ELSIF p_action = 'cancel' THEN
        IF (
            v_role = 'customer'
            AND v_old <> 'Pending'
        ) OR (
            v_role IN ('admin','staff')
            AND v_old NOT IN ('Pending','Approved')
        ) THEN
            RAISE EXCEPTION 'GFLEET_INVALID_TRANSITION'
                USING ERRCODE = 'P0001';
        END IF;

        IF p_reason IS NOT NULL AND (
            pg_catalog.length(pg_catalog.btrim(p_reason)) = 0
            OR pg_catalog.length(p_reason) > 1000
        ) THEN
            RAISE EXCEPTION 'GFLEET_INVALID_REASON'
                USING ERRCODE = 'P0001';
        END IF;

        v_new := 'Cancelled';

        UPDATE public."BOOKINGS"
        SET booking_status = 'Cancelled',
            cancellation_reason = p_reason
        WHERE booking_id = p_booking_id
        RETURNING * INTO b;

    -- Pickup
    ELSIF p_action = 'pickup' THEN
        IF v_old <> 'Approved' THEN
            RAISE EXCEPTION 'GFLEET_INVALID_TRANSITION'
                USING ERRCODE = 'P0001';
        END IF;

        v_now := pg_catalog.transaction_timestamp()
                 AT TIME ZONE 'Asia/Manila';

        IF v_now < b.start_date THEN
            RAISE EXCEPTION 'GFLEET_PICKUP_TOO_EARLY'
                USING ERRCODE = 'P0001';
        END IF;

        IF v_vehicle_status IS DISTINCT FROM
            'Available'::public.status
           OR EXISTS (
                SELECT 1
                FROM public."BOOKINGS" x
                WHERE x.vehicle_id = v_vehicle
                  AND x.booking_id <> p_booking_id
                  AND x.booking_status =
                      'Active'::public.rental_booking_status
           ) THEN
            RAISE EXCEPTION 'GFLEET_VEHICLE_UNAVAILABLE'
                USING ERRCODE = 'P0001';
        END IF;

        v_new := 'Active';

        UPDATE public."BOOKINGS"
        SET booking_status = 'Active',
            actual_pickup_at = pg_catalog.transaction_timestamp()
        WHERE booking_id = p_booking_id
        RETURNING * INTO b;

        UPDATE public."VEHICLE"
        SET status = 'Rented'::public.status
        WHERE vehicle_id = v_vehicle;

    -- Return
    ELSIF p_action = 'return' THEN
        IF v_old <> 'Active' THEN
            RAISE EXCEPTION 'GFLEET_INVALID_TRANSITION'
                USING ERRCODE = 'P0001';
        END IF;

        v_new := 'Completed';

        UPDATE public."BOOKINGS"
        SET booking_status = 'Completed',
            actual_return_at = pg_catalog.transaction_timestamp()
        WHERE booking_id = p_booking_id
        RETURNING * INTO b;

        UPDATE public."VEHICLE" v
        SET status = 'Available'::public.status
        WHERE v.vehicle_id = v_vehicle
          AND v.status = 'Rented'::public.status
          AND NOT EXISTS (
              SELECT 1
              FROM public."BOOKINGS" x
              WHERE x.vehicle_id = v_vehicle
                AND x.booking_status =
                    'Active'::public.rental_booking_status
          );

    ELSE
        RAISE EXCEPTION 'GFLEET_INVALID_BOOKING_INPUT'
            USING ERRCODE = 'P0001';
    END IF;

    -- Preserve history and audit behavior
    INSERT INTO public."BOOKING_STATUS_HISTORY" (
        booking_id,
        previous_status,
        new_status,
        changed_by,
        reason
    )
    VALUES (
        p_booking_id,
        v_old,
        v_new,
        v_actor,
        p_reason
    );

    PERFORM private.gfleet_booking_write_audit(
        v_actor,
        'booking.' || p_action,
        p_booking_id,
        v_old,
        v_new
    );

    RETURN pg_catalog.jsonb_build_object(
        'booking',
        pg_catalog.jsonb_build_object(
            'booking_id', b.booking_id,
            'customer_id', b.customer_id,
            'vehicle_id', b.vehicle_id,
            'start_date', b.start_date,
            'end_date', b.end_date,
            'total_amount', b.total_amount,
            'booking_status', b.booking_status,
            'created_at', b.created_at,
            'actual_pickup_at', b.actual_pickup_at,
            'actual_return_at', b.actual_return_at
        )
    );
END;
$$;
```
