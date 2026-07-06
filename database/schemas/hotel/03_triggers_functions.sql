-- Triggers and functions for the hotel bookings database
-- These help with data consistency and auditing

-- Function to automatically update the updated_at timestamp
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = CURRENT_TIMESTAMP;
    RETURN NEW;
END;
$$ language 'plpgsql';

-- Trigger for hotel_bookings table
CREATE TRIGGER update_hotel_bookings_updated_at 
BEFORE UPDATE ON hotel_bookings 
FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

-- Trigger for organizations table
CREATE TRIGGER update_organizations_updated_at 
BEFORE UPDATE ON organizations 
FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

-- Trigger for hotels table
CREATE TRIGGER update_hotels_updated_at 
BEFORE UPDATE ON hotels 
FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

-- Function to log booking events automatically
-- This creates an audit trail when bookings change
CREATE OR REPLACE FUNCTION log_booking_event()
RETURNS TRIGGER AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        INSERT INTO booking_events (booking_id, event_type, payload)
        VALUES (
            NEW.id,
            'booking_created',
            jsonb_build_object(
                'amount', NEW.amount,
                'city', NEW.city,
                'checkin_date', NEW.checkin_date::text,
                'checkout_date', NEW.checkout_date::text
            )
        );
    ELSIF TG_OP = 'UPDATE' THEN
        -- Log status changes
        IF OLD.status != NEW.status THEN
            INSERT INTO booking_events (booking_id, event_type, payload)
            VALUES (
                NEW.id,
                'status_changed',
                jsonb_build_object(
                    'old_status', OLD.status,
                    'new_status', NEW.status,
                    'changed_at', CURRENT_TIMESTAMP
                )
            );
        END IF;
        
        -- Log amount changes
        IF OLD.amount != NEW.amount THEN
            INSERT INTO booking_events (booking_id, event_type, payload)
            VALUES (
                NEW.id,
                'amount_changed',
                jsonb_build_object(
                    'old_amount', OLD.amount,
                    'new_amount', NEW.amount,
                    'change_percentage', ROUND(((NEW.amount - OLD.amount) / OLD.amount * 100)::numeric, 2)
                )
            );
        END IF;
    END IF;
    
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Trigger to log booking events
CREATE TRIGGER log_booking_events
AFTER INSERT OR UPDATE ON hotel_bookings
FOR EACH ROW EXECUTE FUNCTION log_booking_event();

-- Function to check booking conflicts (prevent double booking)
CREATE OR REPLACE FUNCTION check_booking_conflict()
RETURNS TRIGGER AS $$
DECLARE
    conflict_count INTEGER;
BEGIN
    -- Check if there's already a booking for the same hotel in the same date range
    SELECT COUNT(*) INTO conflict_count
    FROM hotel_bookings
    WHERE hotel_id = NEW.hotel_id
      AND id != NEW.id  -- Exclude current booking (for updates)
      AND status NOT IN ('cancelled', 'no_show')  -- Ignore cancelled bookings
      AND (
        -- Overlap condition
        (checkin_date <= NEW.checkout_date AND checkout_date >= NEW.checkin_date)
      );
    
    IF conflict_count > 0 THEN
        RAISE EXCEPTION 'Booking conflict: Hotel % already has a booking during % to %',
            NEW.hotel_id, NEW.checkin_date, NEW.checkout_date;
    END IF;
    
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Trigger to prevent booking conflicts
CREATE TRIGGER prevent_booking_conflict
BEFORE INSERT OR UPDATE ON hotel_bookings
FOR EACH ROW EXECUTE FUNCTION check_booking_conflict();

-- Function to calculate booking duration
CREATE OR REPLACE FUNCTION calculate_booking_duration(booking_id UUID)
RETURNS INTEGER AS $$
DECLARE
    duration INTEGER;
BEGIN
    SELECT (checkout_date - checkin_date) INTO duration
    FROM hotel_bookings
    WHERE id = booking_id;
    
    RETURN duration;
END;
$$ LANGUAGE plpgsql;

-- Function to get booking statistics for an organization
CREATE OR REPLACE FUNCTION get_organization_stats(org_uuid UUID)
RETURNS TABLE (
    total_bookings BIGINT,
    total_revenue NUMERIC,
    avg_booking_value NUMERIC,
    most_common_city VARCHAR,
    last_booking_date TIMESTAMP
) AS $$
BEGIN
    RETURN QUERY
    SELECT 
        COUNT(*)::BIGINT,
        COALESCE(SUM(amount), 0),
        COALESCE(AVG(amount), 0),
        MODE() WITHIN GROUP (ORDER BY city),
        MAX(created_at)
    FROM hotel_bookings
    WHERE org_id = org_uuid;
END;
$$ LANGUAGE plpgsql;

-- View for current active bookings
CREATE VIEW active_bookings AS
SELECT 
    hb.*,
    h.name as hotel_name,
    o.name as organization_name,
    (hb.checkout_date - hb.checkin_date) as nights
FROM hotel_bookings hb
JOIN hotels h ON hb.hotel_id = h.id
JOIN organizations o ON hb.org_id = o.id
WHERE hb.status IN ('confirmed', 'pending')
  AND hb.checkout_date >= CURRENT_DATE
ORDER BY hb.checkin_date;

-- Grant permissions (adjust as needed for your setup)
GRANT SELECT ON active_bookings TO PUBLIC;
GRANT EXECUTE ON FUNCTION calculate_booking_duration TO PUBLIC;
GRANT EXECUTE ON FUNCTION get_organization_stats TO PUBLIC;