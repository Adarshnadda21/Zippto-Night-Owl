# 1. How many **delivered orders** are there after cleaning (all 16 weeks)? 
SELECT COUNT(DISTINCT order_id) AS delivered_orders
FROM orders
WHERE UPPER(TRIM(status)) = 'DELIVERED'
  AND REPLACE(UPPER(TRIM(is_test)), CHAR(13), '') = 'FALSE';
  
# 2. What is the **net GMV** (GMV minus refunds) by city since launch? # Rank the cities.

WITH delivered AS (
    SELECT
        order_id,
        TRIM(city) AS city,
        CAST(gmv AS DECIMAL(12,2)) AS gmv
    FROM orders
    WHERE UPPER(TRIM(status)) = 'DELIVERED'
      AND REPLACE(UPPER(TRIM(is_test)), CHAR(13), '') = 'FALSE'
      AND created_at_date >= '2026-09-28'
),

refunds AS (
    SELECT
        order_id,
        SUM(ABS(CAST(gmv AS DECIMAL(12,2)))) AS refund_gmv
    FROM orders
    WHERE UPPER(TRIM(status)) = 'REFUNDED'
    GROUP BY order_id
),

city_gmv AS (
    SELECT
        d.city,
        SUM(d.gmv) AS total_gmv,
        SUM(COALESCE(r.refund_gmv, 0)) AS total_refunds,
        SUM(d.gmv) - SUM(COALESCE(r.refund_gmv, 0)) AS net_gmv
    FROM delivered d
    LEFT JOIN refunds r
        ON d.order_id = r.order_id
    GROUP BY d.city
)

SELECT
    DENSE_RANK() OVER (ORDER BY net_gmv DESC) AS city_rank,
    city,
    ROUND(total_gmv, 2) AS total_gmv,
    ROUND(total_refunds, 2) AS total_refunds,
    ROUND(net_gmv, 2) AS net_gmv
FROM city_gmv
ORDER BY net_gmv DESC;

# 3. What **share of orders** since launch are night orders (%)?

SELECT
    COUNT(*) AS total_orders,

    SUM(
        CASE
            WHEN CAST(LEFT(TRIM(`Time`), 2) AS UNSIGNED) < 4
            THEN 1 ELSE 0
        END
    ) AS night_orders,

    ROUND(
        SUM(
            CASE
                WHEN CAST(LEFT(TRIM(`Time`), 2) AS UNSIGNED) < 4
                THEN 1 ELSE 0
            END
        ) * 100.0 / COUNT(*),
        2
    ) AS night_order_share
FROM orders
WHERE UPPER(TRIM(status)) = 'DELIVERED'
  AND REPLACE(UPPER(TRIM(is_test)), CHAR(13), '') = 'FALSE'
  AND created_at_date >= '2026-09-28';
  
  
  
#4. What is the **average order value** (GMV) of night orders and of day orders since launch? 

SELECT
    CASE
        WHEN TIME(created_at) >= '00:00:00'
         AND TIME(created_at) < '04:00:00'
        THEN 'Night'
        ELSE 'Day'
    END AS order_period,

    COUNT(DISTINCT order_id) AS total_orders,

    ROUND(SUM(gmv) / COUNT(DISTINCT order_id), 2)
        AS average_order_value

FROM orders

WHERE LOWER(TRIM(status)) = 'delivered'
  AND is_test = 0
  AND created_at >= '2026-09-28 00:00:00'

GROUP BY order_period
ORDER BY average_order_value DESC;

# 5. What is the **on-time %** (delivered within the promised minutes) for night and for day orders since launch?
SELECT
    CASE
        WHEN CAST(LEFT(TRIM(`Time`), 2) AS UNSIGNED) < 4
        THEN 'Night'
        ELSE 'Day'
    END AS order_period,

    COUNT(DISTINCT order_id) AS total_orders,

    COUNT(DISTINCT CASE
        WHEN CAST(TRIM(delivered_minutes) AS UNSIGNED)
           <= CAST(TRIM(promised_minutes) AS UNSIGNED)
        THEN order_id
    END) AS on_time_orders,

    ROUND(
        COUNT(DISTINCT CASE
            WHEN CAST(TRIM(delivered_minutes) AS UNSIGNED)
               <= CAST(TRIM(promised_minutes) AS UNSIGNED)
            THEN order_id
        END) * 100.0
        / COUNT(DISTINCT order_id),
        2
    ) AS on_time_percentage

FROM orders
WHERE UPPER(TRIM(status)) = 'DELIVERED'
  AND REPLACE(UPPER(TRIM(is_test)), CHAR(13), '') = 'FALSE'
  AND created_at_date >= '2026-09-28'

GROUP BY order_period
ORDER BY order_period;

# 5.  What is the **on-time %** (delivered within the promised minutes) for night and for day orders since launch?

 SELECT
    CASE
        WHEN CAST(LEFT(TRIM(`Time`), 2) AS UNSIGNED) < 4
        THEN 'Night'
        ELSE 'Day'
    END AS period,

    COUNT(DISTINCT order_id) AS total_orders,

    COUNT(DISTINCT CASE
        WHEN CAST(TRIM(delivered_minutes) AS UNSIGNED)
           <= CAST(TRIM(promised_minutes) AS UNSIGNED)
        THEN order_id
    END) AS on_time_orders,

    ROUND(
        COUNT(DISTINCT CASE
            WHEN CAST(TRIM(delivered_minutes) AS UNSIGNED)
               <= CAST(TRIM(promised_minutes) AS UNSIGNED)
            THEN order_id
        END) * 100.0
        / COUNT(DISTINCT order_id), 2
    ) AS on_time_percentage

FROM orders
WHERE UPPER(TRIM(status)) = 'DELIVERED'
  AND REPLACE(UPPER(TRIM(is_test)), CHAR(13), '') = 'FALSE'
  AND created_at_date >= '2026-09-28'
GROUP BY period;   
    
# 6. What is the **contribution margin per order** for night and for day orders since launch (net revenue after discounts, minus rider cost, packaging and night store cost, including store-nights with no orders)?
WITH orders_clean AS (
    SELECT
        order_id,
        store_id,
        CAST(LEFT(TRIM(`Time`), 2) AS UNSIGNED) AS order_hour,
        CAST(gmv AS DECIMAL(12,2)) AS gmv,
        CAST(discount AS DECIMAL(12,2)) AS discount,
        CAST(delivery_fee AS DECIMAL(12,2)) AS delivery_fee
    FROM orders
    WHERE status = 'DELIVERED'
      AND REPLACE(TRIM(is_test), CHAR(13), '') = 'FALSE'
      AND created_at_date >= '2026-09-28'
),

night_cost AS (
    SELECT
        COUNT(*) * 2300 AS total_night_cost
    FROM Stores
    WHERE REPLACE(UPPER(TRIM(night_enabled)), CHAR(13), '') IN ('TRUE', '1')
),

summary AS (
    SELECT
        CASE
            WHEN o.order_hour < 4 THEN 'Night'
            ELSE 'Day'
        END AS period,

        COUNT(DISTINCT o.order_id) AS total_orders,

        SUM(
            0.22 * (o.gmv - o.discount) + o.delivery_fee
        ) AS net_revenue,

        SUM(COALESCE(c.rider_cost_per_order, 0)) AS rider_cost,

        COUNT(DISTINCT o.order_id) * 7 AS packaging_cost

    FROM orders_clean o
    LEFT JOIN cost_rider_by_hour c
        ON o.order_hour = c.hour

    GROUP BY period
)

SELECT
    s.period,
    s.total_orders,
    ROUND(s.net_revenue, 2) AS net_revenue,
    ROUND(s.rider_cost, 2) AS rider_cost,
    s.packaging_cost,

    CASE
        WHEN s.period = 'Night' THEN n.total_night_cost
        ELSE 0
    END AS night_store_cost,

    ROUND(
        (
            s.net_revenue
            - s.rider_cost
            - s.packaging_cost
            - CASE
                WHEN s.period = 'Night' THEN n.total_night_cost
                ELSE 0
              END
        ) / s.total_orders,
        2
    ) AS contribution_margin_per_order

FROM summary s
CROSS JOIN night_cost n
ORDER BY s.period;


 #7. Which **city** has the most negative contribution margin per night order?
 
 
  WITH night_orders AS (
    SELECT
        o.order_id,
        o.city,
        o.store_id,
        CAST(LEFT(TRIM(o.`Time`), 2) AS UNSIGNED) AS order_hour,
        CAST(o.gmv AS DECIMAL(12,2)) AS gmv,
        CAST(o.discount AS DECIMAL(12,2)) AS discount,
        CAST(o.delivery_fee AS DECIMAL(12,2)) AS delivery_fee
    FROM orders o
    WHERE UPPER(TRIM(o.status)) = 'DELIVERED'
      AND REPLACE(UPPER(TRIM(o.is_test)), CHAR(13), '') = 'FALSE'
      AND o.created_at_date >= '2026-09-28'
      AND CAST(LEFT(TRIM(o.`Time`), 2) AS UNSIGNED) < 4
),
city_summary AS (
    SELECT
        n.city,
        COUNT(DISTINCT n.order_id) AS night_orders,
        SUM(0.22 * (n.gmv - n.discount) + n.delivery_fee) AS net_revenue,
        SUM(COALESCE(c.rider_cost_per_order, 0)) AS rider_cost,
        COUNT(DISTINCT n.order_id) * 7 AS packaging_cost
    FROM night_orders n
    LEFT JOIN cost_rider_by_hour c
        ON n.order_hour = c.hour
    GROUP BY n.city
),
store_cost AS (
    SELECT
        city,
        COUNT(*) * 2300 *
        (DATEDIFF('2026-11-23', '2026-09-28') + 1) AS total_store_cost
    FROM Stores
    WHERE REPLACE(UPPER(TRIM(night_enabled)), CHAR(13), '') IN ('TRUE', '1')
    GROUP BY city
)
SELECT
    s.city,
    s.night_orders,
    ROUND(s.net_revenue, 2) AS net_revenue,
    ROUND(s.rider_cost, 2) AS rider_cost,
    s.packaging_cost,
    COALESCE(sc.total_store_cost, 0) AS night_store_cost,
    ROUND(
        (s.net_revenue - s.rider_cost - s.packaging_cost
         - COALESCE(sc.total_store_cost, 0)) / s.night_orders,
        2
    ) AS contribution_margin_per_order
FROM city_summary s
LEFT JOIN store_cost sc ON s.city = sc.city
ORDER BY contribution_margin_per_order ASC;


# 8. What is the **night repeat rate**: of customers with at least one night order since launch, what % placed 2 or more?

WITH customer_orders AS (
    SELECT
        customer_id,
        COUNT(DISTINCT order_id) AS night_orders
    FROM orders
    WHERE UPPER(TRIM(status)) = 'DELIVERED'
      AND REPLACE(UPPER(TRIM(is_test)), CHAR(13), '') = 'FALSE'
      AND created_at_date >= '2026-09-28'
      AND CAST(LEFT(TRIM(`Time`), 2) AS UNSIGNED) < 4
    GROUP BY customer_id
)
SELECT
    COUNT(*) AS night_customers,
    SUM(CASE WHEN night_orders >= 2 THEN 1 ELSE 0 END)
        AS repeat_customers,
    ROUND(
        SUM(CASE WHEN night_orders >= 2 THEN 1 ELSE 0 END)
        * 100.0 / COUNT(*), 2
    ) AS night_repeat_rate
FROM customer_orders;

#9. What is the **refund rate** (refunded GMV as % of GMV) for night and for day orders since launch?

WITH delivered AS (
    SELECT
        order_id,
        CASE
            WHEN CAST(LEFT(TRIM(`Time`), 2) AS UNSIGNED) < 4
            THEN 'Night'
            ELSE 'Day'
        END AS period,
        CAST(gmv AS DECIMAL(12,2)) AS gmv
    FROM orders
    WHERE UPPER(TRIM(status)) = 'DELIVERED'
      AND REPLACE(UPPER(TRIM(is_test)), CHAR(13), '') = 'FALSE'
      AND created_at_date >= '2026-09-28'
),
refunds AS (
    SELECT
        order_id,
        SUM(ABS(CAST(gmv AS DECIMAL(12,2)))) AS refunded_gmv
    FROM orders
    WHERE UPPER(TRIM(status)) = 'REFUNDED'
    GROUP BY order_id
)
SELECT
    d.period,
    ROUND(SUM(d.gmv), 2) AS total_gmv,
    ROUND(SUM(COALESCE(r.refunded_gmv, 0)), 2) AS refunded_gmv,
    ROUND(
        SUM(COALESCE(r.refunded_gmv, 0)) * 100
        / NULLIF(SUM(d.gmv), 0),
        2
    ) AS refund_rate
FROM delivered d
LEFT JOIN refunds r
    ON d.order_id = r.order_id
GROUP BY d.period
ORDER BY d.period;



# 10. How many **duplicate order rows** did you remove?
SELECT
    COUNT(*) AS total_rows,
    COUNT(DISTINCT order_id) AS unique_orders,
    COUNT(*) - COUNT(DISTINCT order_id) AS duplicate_rows
FROM orders;

# "Zero duplicate order rows were identified within each status category. The 10,005 additional rows represent separate refund records, not duplicate orders."


# 11. How many **raw rows** have timestamps stamped in UTC

SELECT
    source_system,
    COUNT(*) AS total_rows,
    MIN(created_at) AS first_date,
    MAX(created_at) AS last_date
FROM orders
GROUP BY source_system;

SELECT
    source_system,
    MIN(`Time`) AS earliest_time,
    MAX(`Time`) AS latest_time,
    COUNT(*) AS total_rows
FROM orders
GROUP BY source_system;


# Experiment: how many **night orders per assigned user** did the free-delivery group and the control group place since launch, and what is the % lift?

WITH assigned_users AS (
    SELECT
        customer_id,
        experiment_group
    FROM experiment_assignment
),

night_orders AS (
    SELECT
        customer_id,
        COUNT(DISTINCT order_id) AS night_orders
    FROM orders
    WHERE UPPER(TRIM(status)) = 'DELIVERED'
      AND REPLACE(UPPER(TRIM(is_test)), CHAR(13), '') = 'FALSE'
      AND created_at_date >= '2026-09-28'
      AND CAST(LEFT(TRIM(`Time`), 2) AS UNSIGNED) < 4
    GROUP BY customer_id
)

SELECT
    a.experiment_group,
    COUNT(DISTINCT a.customer_id) AS assigned_users,
    SUM(COALESCE(n.night_orders, 0)) AS total_night_orders,
    ROUND(
        SUM(COALESCE(n.night_orders, 0)) /
        COUNT(DISTINCT a.customer_id), 4
    ) AS night_orders_per_user
FROM assigned_users a
LEFT JOIN night_orders n
    ON a.customer_id = n.customer_id
GROUP BY a.experiment_group;

