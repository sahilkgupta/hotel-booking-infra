-- Query performance examples for hotel booking database
-- I use these to check and optimize the most important queries

-- Turn on timing so we can see how long queries take
\timing

-- ========================================================================
-- 1. OUR OPTIMIZED QUERY (the main one from the assessment)
-- ========================================================================

-- This is the query we optimized with our index
EXPLAIN (ANALYZE, BUFFERS)
SELECT org_id, status, COUNT(*), SUM(amount)
FROM hotel_bookings
WHERE city = 'delhi'
  AND created_at >= NOW() - INTERVAL '30 days'
GROUP BY org_id, status;

-- Why the index works:
-- idx_hotel_bookings_analytics (city, created_at DESC, org_id, status)
-- 1. city = first filter (most selective)
-- 2. created_at DESC = date range filter, recent first
-- 3. org_id, status = covering index for GROUP BY

-- ========================================================================
-- 2. OTHER USEFUL QUERIES FOR OUR APP
-- ========================================================================

-- Find active bookings for a hotel
EXPLAIN (ANALYZE, BUFFERS)
SELECT 
    hotel_id,
    COUNT(*) as active_bookings,
    SUM(amount) as total_revenue
FROM hotel_bookings
WHERE status IN ('confirmed', 'checked_in')
  AND checkin_date >= NOW()
  AND checkout_date <= NOW() + INTERVAL '30 days'
GROUP BY hotel_id
ORDER BY total_revenue DESC;

-- Daily booking trends
EXPLAIN (ANALYZE, BUFFERS)
SELECT 
    DATE(created_at) as booking_date,
    city,
    COUNT(*) as bookings,
    AVG(amount) as avg_amount
FROM hotel_bookings
WHERE created_at >= NOW() - INTERVAL '7 days'
GROUP BY DATE(created_at), city
ORDER BY booking_date DESC, bookings DESC;

-- Organization performance
EXPLAIN (ANALYZE, BUFFERS)
SELECT 
    org_id,
    COUNT(*) as total_bookings,
    SUM(amount) as total_revenue,
    AVG(amount) as avg_booking_value,
    COUNT(DISTINCT city) as cities_covered
FROM hotel_bookings
GROUP BY org_id
ORDER BY total_revenue DESC;

-- ========================================================================
-- 3. CHECKING INDEX USAGE (make sure our indexes are working)
-- ========================================================================

-- Which indexes are actually being used?
SELECT 
    schemaname,
    tablename,
    indexname,
    idx_scan as times_used,
    CASE 
        WHEN idx_scan = 0 THEN '⚠️ Never used'
        WHEN idx_scan < 10 THEN 'Rarely used'
        ELSE '✓ Frequently used'
    END as usage
FROM pg_stat_user_indexes
ORDER BY idx_scan DESC;

-- Index sizes (are they getting too big?)
SELECT 
    tablename,
    indexname,
    pg_size_pretty(pg_relation_size(indexrelid)) as size,
    pg_size_pretty(pg_relation_size(indrelid)) as table_size
FROM pg_indexes
WHERE schemaname = 'public'
ORDER BY pg_relation_size(indexrelid) DESC;

-- ========================================================================
-- 4. SLOW QUERY DETECTION
-- ========================================================================

-- Check for slow queries (if pg_stat_statements is enabled)
-- Note: This requires extension: CREATE EXTENSION pg_stat_statements;
SELECT 
    LEFT(query, 100) as query_snippet,
    calls,
    total_time,
    mean_time,
    rows / calls as avg_rows
FROM pg_stat_statements
WHERE query NOT LIKE '%pg_stat%'
ORDER BY mean_time DESC
LIMIT 10;

-- ========================================================================
-- 5. TABLE STATS (good to know for capacity planning)
-- ========================================================================

-- How big is our data?
SELECT 
    tablename,
    pg_size_pretty(pg_total_relation_size(quote_ident(tablename))) as total_size,
    pg_size_pretty(pg_relation_size(quote_ident(tablename))) as table_size,
    pg_size_pretty(pg_total_relation_size(quote_ident(tablename)) - pg_relation_size(quote_ident(tablename))) as index_size,
    (SELECT COUNT(*) FROM hotel_bookings) as booking_count,
    (SELECT COUNT(*) FROM booking_events) as event_count
FROM pg_tables
WHERE schemaname = 'public'
ORDER BY pg_total_relation_size(quote_ident(tablename)) DESC;

-- ========================================================================
-- 6. TESTING DIFFERENT QUERY PATTERNS
-- ========================================================================

-- Pattern 1: Date range queries (very common)
\timing
SELECT * FROM hotel_bookings 
WHERE created_at BETWEEN '2024-01-01' AND '2024-12-31'
LIMIT 100;

-- Pattern 2: Status filtering
\timing
SELECT * FROM hotel_bookings 
WHERE status = 'cancelled'
  AND amount > 1000
LIMIT 50;

-- Pattern 3: City-based aggregation
\timing
SELECT city, COUNT(*), SUM(amount), AVG(amount)
FROM hotel_bookings
GROUP BY city
ORDER BY COUNT(*) DESC;

-- ========================================================================
-- 7. EVENT TABLE QUERIES (audit trail)
-- ========================================================================

-- Recent events for debugging
SELECT 
    booking_id,
    event_type,
    created_at,
    LEFT(payload::text, 50) as payload_preview
FROM booking_events
WHERE created_at >= NOW() - INTERVAL '1 day'
ORDER BY created_at DESC
LIMIT 20;

-- Event statistics
SELECT 
    event_type,
    COUNT(*) as event_count,
    MIN(created_at) as first_event,
    MAX(created_at) as last_event
FROM booking_events
GROUP BY event_type
ORDER BY event_count DESC;

-- ========================================================================
-- 8. MAINTENANCE QUERIES
-- ========================================================================

-- Check for table bloat
SELECT 
    schemaname,
    tablename,
    n_dead_tup as dead_tuples,
    n_live_tup as live_tuples,
    ROUND(n_dead_tup::numeric * 100 / (n_live_tup + n_dead_tup), 2) as dead_percentage
FROM pg_stat_user_tables
WHERE n_live_tup > 0
ORDER BY dead_percentage DESC;

-- When to consider VACUUM:
-- - dead_tuples > 10% of live_tuples
-- - dead_tuples > 1000

-- ========================================================================
-- 9. BACKUP VERIFICATION QUERIES
-- ========================================================================

-- After restore, verify data integrity
SELECT 
    'hotel_bookings' as table_name,
    COUNT(*) as row_count,
    MIN(created_at) as oldest_record,
    MAX(created_at) as newest_record
FROM hotel_bookings
UNION ALL
SELECT 
    'booking_events' as table_name,
    COUNT(*) as row_count,
    MIN(created_at) as oldest_record,
    MAX(created_at) as newest_record
FROM booking_events;

-- ========================================================================
-- 10. PERFORMANCE TIPS I'VE LEARNED
-- ========================================================================

-- 1. Always use EXPLAIN (ANALYZE, BUFFERS) to see query plans
-- 2. Index column order matters: most selective first
-- 3. Covering indexes (include all SELECT columns) can be 10x faster
-- 4. Watch for sequential scans on large tables
-- 5. Partition by date if table grows beyond 10M rows
-- 6. Use connection pooling (like PgBouncer) for web apps
-- 7. Monitor pg_stat_statements for slow query patterns
-- 8. Regular VACUUM ANALYZE keeps statistics fresh
-- 9. Consider read replicas for reporting queries
-- 10. Test with realistic data volumes, not just 100 rows

-- Turn timing off
\timing off

-- ========================================================================
-- BONUS: QUICK DIAGNOSTICS
-- ========================================================================

-- Current activity
SELECT 
    datname as database,
    usename as user,
    state,
    COUNT(*) as connections
FROM pg_stat_activity 
GROUP BY datname, usename, state;

-- Locks (if things seem stuck)
SELECT 
    relation::regclass as locked_table,
    mode,
    granted
FROM pg_locks 
WHERE relation IS NOT NULL
LIMIT 10;