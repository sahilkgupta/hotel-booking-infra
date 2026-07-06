-- Generate sample hotel bookings for testing
-- Focus on Delhi to make the optimization query interesting

-- Helper function to generate random dates
-- We'll use a WITH clause to generate test data

WITH 
-- Get all organizations and hotels
org_hotel_combinations AS (
  SELECT o.id as org_id, h.id as hotel_id, h.city
  FROM organizations o
  CROSS JOIN hotels h
  WHERE random() < 0.3  -- Only some combinations
),

-- Generate booking dates (last 60 days to future 30 days)
date_range AS (
  SELECT generate_series(
    CURRENT_DATE - INTERVAL '60 days',
    CURRENT_DATE + INTERVAL '30 days',
    '1 day'::interval
  )::date as booking_date
),

-- Create booking data
booking_data AS (
  SELECT 
    ROW_NUMBER() OVER() as rn,
    oh.org_id,
    oh.hotel_id,
    oh.city,
    dr.booking_date as created_at,
    -- Checkin date is 0-30 days from creation
    dr.booking_date + (random() * 30)::integer as checkin_date,
    -- Random status distribution
    CASE 
      WHEN random() < 0.6 THEN 'confirmed'
      WHEN random() < 0.8 THEN 'pending'
      WHEN random() < 0.95 THEN 'completed'
      ELSE 'cancelled'
    END as status,
    -- Different prices by city
    CASE oh.city
      WHEN 'delhi' THEN (random() * 15000 + 5000)::numeric(12,2)
      WHEN 'mumbai' THEN (random() * 18000 + 6000)::numeric(12,2)
      WHEN 'bangalore' THEN (random() * 12000 + 4000)::numeric(12,2)
      WHEN 'hyderabad' THEN (random() * 10000 + 3500)::numeric(12,2)
      WHEN 'chennai' THEN (random() * 11000 + 4000)::numeric(12,2)
      ELSE (random() * 8000 + 3000)::numeric(12,2)
    END as amount
  FROM org_hotel_combinations oh
  CROSS JOIN date_range dr
  WHERE 
    -- Bias toward Delhi for the optimization query
    CASE 
      WHEN oh.city = 'delhi' THEN random() < 0.4
      ELSE random() < 0.1
    END
    AND rn <= 200  -- Limit total bookings
)

-- Insert the bookings
INSERT INTO hotel_bookings (org_id, hotel_id, city, checkin_date, checkout_date, amount, status, created_at)
SELECT 
  org_id,
  hotel_id,
  city,
  checkin_date,
  -- Stay 1-7 nights
  checkin_date + (1 + (random() * 6)::integer) as checkout_date,
  amount,
  status,
  created_at + (random() * interval '24 hours') as created_at
FROM booking_data
WHERE rn <= 150;  -- Get about 150 bookings total

-- Show what we created
SELECT 
  'Total Bookings' as metric,
  COUNT(*)::text as value
FROM hotel_bookings

UNION ALL

SELECT 
  'Delhi Bookings' as metric,
  COUNT(*)::text as value
FROM hotel_bookings 
WHERE city = 'delhi'

UNION ALL

SELECT 
  'Recent Bookings (30d)' as metric,
  COUNT(*)::text as value
FROM hotel_bookings 
WHERE created_at >= CURRENT_DATE - INTERVAL '30 days'

UNION ALL

SELECT 
  'Total Revenue' as metric,
  SUM(amount)::text as value
FROM hotel_bookings

UNION ALL

SELECT 
  'Organizations with Bookings' as metric,
  COUNT(DISTINCT org_id)::text as value
FROM hotel_bookings;