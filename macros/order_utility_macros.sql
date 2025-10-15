{%- macro calc_item_discount(addl, item, qty) -%}
    (COALESCE({{ addl }}, 0) + COALESCE({{ item }}, 0)) * COALESCE({{ qty }}, 0)
{%- endmacro -%}


{%- macro calculate_delivery_window_rounded(estimated_arrival, buffer_minutes=90) -%}
    CASE 
        -- Handle NULL case with meaningful message
        WHEN {{ estimated_arrival }} IS NULL THEN 
            'Standard delivery window 10:00 AM to 06:00 PM'
        ELSE
            -- Calculate delivery window with 15-minute rounding + buffer
            to_char(
                date_trunc('hour', {{ estimated_arrival }}) + 
                ((EXTRACT(minute FROM {{ estimated_arrival }})::int / 15) * 15 - {{ buffer_minutes }}) * INTERVAL '1 minute', 
                'FMHH12:MI AM'
            ) || ' - ' || 
            to_char(
                date_trunc('hour', {{ estimated_arrival }}) + 
                ((EXTRACT(minute FROM {{ estimated_arrival }})::int / 15) * 15 + {{ buffer_minutes }}) * INTERVAL '1 minute', 
                'FMHH12:MI AM'
            )
    END
{%- endmacro -%}


{%- macro get_order_channel(channel, assisted_by_user) -%}
    CASE 
        WHEN {{ channel }} = 'CUSTOMER_APP' AND {{ assisted_by_user }} IS NOT NULL THEN 'ASSISTED_APP'
        WHEN {{ channel }} = 'CUSTOMER_APP' AND {{ assisted_by_user }} IS NULL THEN 'UNASSISTED_APP'
        ELSE {{ channel }}
    END
{%- endmacro -%}


{%- macro get_order_pricing_breakdown(service_sub_type, days_back=7, table_alias='opb') -%}
    SELECT 
        {{ table_alias }}.id,
        {{ table_alias }}.order_id,
        {{ table_alias }}.item_id,
        {{ table_alias }}.item_quantity,
        {{ table_alias }}.type,
        {{ table_alias }}.sub_type,
        {{ table_alias }}.amount,
        {{ table_alias }}.additional_info_type,
        {{ table_alias }}.additional_info_value,
        {{ table_alias }}.comments,
        {{ table_alias }}.meta,
        {{ table_alias }}.created_at,
        {{ table_alias }}.updated_at,
        {{ table_alias }}.variant_id,
        {{ table_alias }}.order_item_id
    FROM bazaar_order.order_pricing_breakdown {{ table_alias }}
    WHERE {{ table_alias }}.created_at >= (date_trunc('day', CURRENT_DATE - INTERVAL '{{ days_back }} days') - INTERVAL '05:00:00')
        AND {{ table_alias }}.type = 'SERVICE'
        AND {{ table_alias }}.sub_type = '{{ service_sub_type }}'
{%- endmacro -%}


{%- macro get_payment_breakdown(payment_mode, days_back=7, payment_alias='p', breakdown_alias='pb') -%}
    SELECT 
        {{ payment_alias }}.reference_id,
        {{ breakdown_alias }}.amount_paid,
        {{ breakdown_alias }}.payment_mode
    FROM bazaar_payment.payment {{ payment_alias }}
    LEFT JOIN bazaar_payment.payment_breakdown {{ breakdown_alias }}
        ON {{ payment_alias }}.id = {{ breakdown_alias }}.payment_id
    WHERE {{ payment_alias }}.created_at >= (date_trunc('day', CURRENT_DATE - INTERVAL '{{ days_back }} days') - INTERVAL '05:00:00')
        AND {{ breakdown_alias }}.created_at >= (date_trunc('day', CURRENT_DATE - INTERVAL '{{ days_back }} days') - INTERVAL '05:00:00')
        AND {{ breakdown_alias }}.payment_mode = '{{ payment_mode }}'
{%- endmacro -%}


{%- macro calculate_original_delivery_date(order_created_at, excluded_days='ARRAY[]::integer[]', holiday_dates='ARRAY[]::date[]') -%}
    (
        SELECT date_val
        FROM generate_series(
            -- Start: Order date + 1 day (next day delivery for most cases)
            ({{ order_created_at }} + INTERVAL '05:00:00')::date + INTERVAL '1 day',
            -- End: Order date + 7 days (reasonable window to find a valid date)
            ({{ order_created_at }} + INTERVAL '05:00:00')::date + INTERVAL '7 days',
            INTERVAL '1 day'
        ) date_val
        WHERE 
            -- Exclude specified days of week
            EXTRACT(dow FROM date_val) <> ALL({{ excluded_days }})
            -- Exclude Pakistan Independence Day (August 14)
            AND (EXTRACT(month FROM date_val) <> 8 OR EXTRACT(day FROM date_val) <> 14)
            -- Exclude holidays
            AND date_val <> ALL({{ holiday_dates }})
            -- Only future dates
            AND date_val > CURRENT_DATE
        ORDER BY date_val
        LIMIT 1  -- Get the first available date (original expected delivery)
    )
{%- endmacro -%}


{%- macro calculate_toggle_delivery_dates(order_created_at, current_expected_delivery_at, excluded_days='ARRAY[]::integer[]', max_days=6, holiday_dates='ARRAY[]::date[]') -%}
    (
        WITH original_calculation AS (
            SELECT {{ calculate_original_delivery_date(order_created_at, excluded_days, holiday_dates) }} AS original_date
        ),
        current_expected AS (
            SELECT ({{ current_expected_delivery_at }} + INTERVAL '05:00:00')::date AS current_expected_date
        ),
        alternative_calculation AS (
            SELECT date_val AS alternative_date
            FROM generate_series(
                -- Start: Order date + 2 days (minimum processing time)
                ({{ order_created_at }} + INTERVAL '05:00:00')::date + INTERVAL '2 days',
                -- End: Order date + max_days
                ({{ order_created_at }} + INTERVAL '05:00:00')::date + ({{ max_days }} || ' days')::interval,
                INTERVAL '1 day'
            ) date_val
            WHERE 
                -- Exclude specified days of week
                EXTRACT(dow FROM date_val) <> ALL({{ excluded_days }})
                -- Exclude Pakistan Independence Day (August 14)
                AND (EXTRACT(month FROM date_val) <> 8 OR EXTRACT(day FROM date_val) <> 14)
                -- Exclude holidays
                AND date_val <> ALL({{ holiday_dates }})
                -- Only future dates
                AND date_val > CURRENT_DATE
                -- Exclude the original expected delivery date
                AND date_val <> (SELECT original_date FROM original_calculation)
            ORDER BY date_val
            LIMIT 1
        )
        SELECT 
            CASE
                WHEN ce.current_expected_date = oc.original_date THEN
                    -- Current is original, so provide alternative
                    COALESCE(
                        jsonb_build_array(to_char(ac.alternative_date, 'YYYY-MM-DD')),
                        '[]'::jsonb
                    )
                ELSE
                    -- Current is not original, so provide original as option to toggle back
                    COALESCE(
                        jsonb_build_array(to_char(oc.original_date, 'YYYY-MM-DD')),
                        '[]'::jsonb
                    )
            END AS result
        FROM original_calculation oc
        CROSS JOIN current_expected ce
        LEFT JOIN alternative_calculation ac ON true
    )
{%- endmacro -%}

