-- Performance indexes for the hotel bookings database
-- These indexes are optimized for the queries we expect to run

-- Main optimization index for the analytics query
-- This is the most important index for performance
CREATE INDEX idx_hotel_bookings_city_created_org_status 
ON hotel_bookings(city, created_at DESC, org_id, status);

-- Why this index works well for our query:
-- 1. 'city' first - quickly filters to Delhi records
-- 2. 'created_at DESC' - keeps recent records together for date range
-- 3. 'org_id, status' - includes GROUP BY columns (covering index)

-- Other useful indexes for common queries

-- Find bookings by organization
CREATE INDEX idx_hotel_bookings_org_id ON hotel_bookings(org_id);

-- Find bookings by hotel
CREATE INDEX idx_hotel_bookings_hotel_id ON hotel_bookings(hotel_id);

-- Find bookings by status
CREATE INDEX idx_hotel_bookings_status ON hotel_bookings(status);

-- Date-based queries
CREATE INDEX idx_hotel_bookings_created_at ON hotel_bookings(created_at DESC);

-- Date range queries (for reports)
CREATE INDEX idx_hotel_bookings_checkin_checkout ON hotel_bookings(checkin_date, checkout_date);

-- Indexes for booking_events table

-- Find events for a specific booking
CREATE INDEX idx_booking_events_booking_id ON booking_events(booking_id);

-- Find events by type
CREATE INDEX idx_booking_events_event_type ON booking_events(event_type);

-- Recent events (for monitoring)
CREATE INDEX idx_booking_events_created_at ON booking_events(created_at DESC);

-- JSONB index for searching payload content
CREATE INDEX idx_booking_events_payload_gin ON booking_events USING gin(payload);

-- Partial indexes for better performance

-- Only index active bookings (most queries look at active ones)
CREATE INDEX idx_hotel_bookings_active_status 
ON hotel_bookings(status) 
WHERE status IN ('confirmed', 'pending');

-- Index for low stock alerts (if we had stock management)
-- CREATE INDEX idx_hotel_bookings_low_stock 
-- ON hotel_bookings(stock_quantity) 
-- WHERE stock_quantity < 10;

-- Materialized views (for complex queries we run often)

-- Daily booking summary (refresh periodically)
CREATE MATERIALIZED VIEW daily_booking_summary AS
SELECT 
    DATE(created_at) as booking_date,
    city,
    status,
    COUNT(*) as total_bookings,
    SUM(amount) as total_revenue,
    AVG(amount) as average_amount,
    COUNT(DISTINCT org_id) as unique_organizations
FROM hotel_bookings
GROUP BY DATE(created_at), city, status
ORDER BY booking_date DESC;

-- Function to refresh materialized view
CREATE OR REPLACE FUNCTION refresh_daily_summary()
RETURNS void AS $$
BEGIN
    REFRESH MATERIALIZED VIEW daily_booking_summary;
END;
$$ LANGUAGE plpgsql;

-- Enable pg_stat_statements for query performance monitoring
-- This helps identify slow queries
CREATE EXTENSION IF NOT EXISTS pg_stat_statements;