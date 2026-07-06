-- Hotel booking database schema
-- Created for the DevOps assessment project
-- Run this to set up the hotel bookings tables

-- Enable UUID extension (for primary keys)
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- hotel_bookings table - main booking records
-- Using UUID for primary key to avoid sequence issues and for distributed systems
CREATE TABLE hotel_bookings (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    
    -- Organization that made the booking
    org_id UUID NOT NULL,
    
    -- Hotel information
    hotel_id VARCHAR(100) NOT NULL,
    city VARCHAR(100) NOT NULL,
    
    -- Booking dates
    checkin_date DATE NOT NULL,
    checkout_date DATE NOT NULL,
    
    -- Financial details
    amount NUMERIC(12,2) NOT NULL,
    
    -- Status tracking
    status VARCHAR(50) NOT NULL,
    
    -- Timestamps
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    
    -- Constraints
    CONSTRAINT chk_amount_positive CHECK (amount > 0),
    CONSTRAINT chk_dates_valid CHECK (checkout_date > checkin_date),
    CONSTRAINT chk_status_valid CHECK (status IN ('pending', 'confirmed', 'cancelled', 'completed', 'no_show'))
);

-- booking_events table - event sourcing for bookings
-- This gives us an audit trail of everything that happens to a booking
CREATE TABLE booking_events (
    id BIGSERIAL PRIMARY KEY,
    
    -- Reference to the booking
    booking_id UUID NOT NULL,
    
    -- What happened
    event_type VARCHAR(100) NOT NULL,
    
    -- Event details (JSON for flexibility)
    payload JSONB,
    
    -- When it happened
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    
    -- Foreign key
    FOREIGN KEY (booking_id) REFERENCES hotel_bookings(id) ON DELETE CASCADE
);

-- organizations table - reference data
CREATE TABLE organizations (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    name VARCHAR(255) NOT NULL,
    type VARCHAR(100),
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- hotels table - reference data
CREATE TABLE hotels (
    id VARCHAR(100) PRIMARY KEY,
    name VARCHAR(255) NOT NULL,
    city VARCHAR(100) NOT NULL,
    address TEXT,
    rating DECIMAL(2,1),
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- Add foreign keys (after creating reference tables)
ALTER TABLE hotel_bookings 
ADD CONSTRAINT fk_booking_org 
FOREIGN KEY (org_id) REFERENCES organizations(id);

ALTER TABLE hotel_bookings 
ADD CONSTRAINT fk_booking_hotel 
FOREIGN KEY (hotel_id) REFERENCES hotels(id);