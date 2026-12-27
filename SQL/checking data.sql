# checking customers
select count(distinct customer_id) as total_customer from customers;

select count(distinct customer_id) as customers from experiment_assignment;
# checking duplicates in order table
select count(order_id) as total_orders from orders;
select count(distinct customer_id) as customers from orders;
select distinct city from orders;

# checking store table :
select count(*) from stores;
select count(distinct store_id) as store from stores;
select city,count(store_id) as store_count from stores
group by city;

# rider 
select count(*) as ridercount from riders;
select city, count(distinct rider_id) as ridercount from riders
group by city;


show databases;

# totalrevenue
SELECT
    city,
    SUM(gmv) AS total_gmv
FROM orders
WHERE LOWER(TRIM(status)) = 'delivered'
  AND is_test = 0
  AND created_at >= '2026-09-28 00:00:00'
GROUP BY city
ORDER BY total_gmv DESC;



SELECT
    created_at,
    `Time`,
    STR_TO_DATE(created_at, '%d-%m-%Y') AS converted_date,
    STR_TO_DATE(`Time`, '%H:%i:%s') AS converted_time
FROM orders
LIMIT 20;



ALTER TABLE orders
ADD COLUMN created_at_date DATE;


SELECT
    COUNT(*) AS total_rows,
    COUNT(created_at_date) AS converted_rows,
    COUNT(*) - COUNT(created_at_date) AS null_dates
FROM orders;


