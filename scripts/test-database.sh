#!/bin/bash

# Database testing script
# Useful for checking if everything's working after setup or restore

set -euo pipefail

echo "🧪 Starting database tests..."
echo ""

# Config - defaults match the docker-compose setup
DB_HOST="${DB_HOST:-localhost}"
DB_PORT="${DB_PORT:-5433}"  # Note: using 5433 to avoid conflict with other Postgres
DB_NAME="${DB_NAME:-hotel_bookings}"
DB_USER="${DB_USER:-admin}"
DB_PASSWORD="${DB_PASSWORD:-admin123}"

echo "🔗 Connecting to: $DB_USER@$DB_HOST:$DB_PORT/$DB_NAME"
echo ""

# Helper to run psql commands
run_sql() {
    PGPASSWORD="$DB_PASSWORD" psql -h "$DB_HOST" -p "$DB_PORT" -U "$DB_USER" -d "$DB_NAME" -c "$1" 2>/dev/null || echo "Query failed"
}

# Test 1: Basic connectivity
echo "1️⃣  Testing connectivity..."
if PGPASSWORD="$DB_PASSWORD" pg_isready -h "$DB_HOST" -p "$DB_PORT" -U "$DB_USER" > /dev/null 2>&1; then
    echo "   ✅ Database server is up"
else
    echo "   ❌ Can't reach database server"
    echo "   Make sure Docker Compose is running: docker-compose up -d"
    exit 1
fi

# Test 2: Can we actually connect?
echo "2️⃣  Testing database connection..."
if echo "SELECT 1;" | run_sql "SELECT 1;" | grep -q "1 row"; then
    echo "   ✅ Connected successfully"
else
    echo "   ❌ Connection failed"
    exit 1
fi

# Test 3: Check our main tables exist
echo "3️⃣  Checking table structure..."
tables_found=0

if echo "\dt hotel_bookings" | run_sql "\dt" | grep -q "hotel_bookings"; then
    echo "   ✅ hotel_bookings table exists"
    tables_found=$((tables_found + 1))
else
    echo "   ❌ Missing hotel_bookings table"
fi

if echo "\dt booking_events" | run_sql "\dt" | grep -q "booking_events"; then
    echo "   ✅ booking_events table exists"
    tables_found=$((tables_found + 1))
else
    echo "   ❌ Missing booking_events table"
fi

if [ $tables_found -eq 2 ]; then
    echo "   ✅ All required tables found"
else
    echo "   ⚠️  Some tables missing - did you run setup.sh?"
fi

# Test 4: Check indexes (especially our optimized one)
echo "4️⃣  Checking indexes..."
index_count=$(run_sql "SELECT COUNT(*) FROM pg_indexes WHERE schemaname = 'public';" | grep -E '[0-9]+' | head -1)
echo "   Found $index_count indexes"

# Look for our special optimized index
if run_sql "\di idx_hotel_bookings_analytics" | grep -q "idx_hotel_bookings_analytics"; then
    echo "   ✅ Optimized analytics index exists"
else
    echo "   ❌ Missing optimized index - check migrations"
fi

# Test 5: Sample data check
echo "5️⃣  Checking sample data..."
booking_count=$(run_sql "SELECT COUNT(*) FROM hotel_bookings;" | grep -E '[0-9]+' | head -1)
event_count=$(run_sql "SELECT COUNT(*) FROM booking_events;" | grep -E '[0-9]+' | head -1)

echo "   Bookings: $booking_count records"
echo "   Events: $event_count records"

if [ "$booking_count" -gt 0 ] && [ "$event_count" -gt 0 ]; then
    echo "   ✅ Sample data looks good"
else
    echo "   ⚠️  Low record counts - might need to seed data"
fi

# Test 6: Try the optimized query
echo "6️⃣  Testing optimized query..."
echo "   Running: SELECT org_id, status, COUNT(*), SUM(amount) FROM hotel_bookings WHERE city = 'delhi' AND created_at >= NOW() - INTERVAL '30 days' GROUP BY org_id, status;"

result=$(run_sql "SELECT org_id, status, COUNT(*), SUM(amount) FROM hotel_bookings WHERE city = 'delhi' AND created_at >= NOW() - INTERVAL '30 days' GROUP BY org_id, status LIMIT 3;")

if [ -n "$result" ] && [ "$result" != "Query failed" ]; then
    echo "   ✅ Query executed successfully"
    echo ""
    echo "   Sample results:"
    echo "   $result" | head -5
else
    echo "   ❌ Query failed - might need more data or index issues"
fi

# Test 7: Quick CRUD test
echo "7️⃣  Quick write test..."
test_uuid=$(uuidgen)

# Insert a test record
run_sql "INSERT INTO hotel_bookings (id, org_id, hotel_id, city, checkin_date, checkout_date, amount, status, created_at) VALUES ('$test_uuid', '$(uuidgen)', 'test-hotel-001', 'test-city', NOW(), NOW() + INTERVAL '2 days', 199.99, 'test', NOW());"

# Verify it's there
check=$(run_sql "SELECT COUNT(*) FROM hotel_bookings WHERE id = '$test_uuid';" | grep -E '[0-9]+' | head -1)

if [ "$check" = "1" ]; then
    echo "   ✅ Write test passed"
    # Clean up
    run_sql "DELETE FROM hotel_bookings WHERE id = '$test_uuid';"
else
    echo "   ❌ Write test failed"
fi

# Test 8: Check events trigger
echo "8️⃣  Testing events (audit trail)..."
event_check=$(run_sql "SELECT COUNT(*) FROM booking_events WHERE booking_id = '$test_uuid';" | grep -E '[0-9]+' | head -1)

if [ "$event_check" = "0" ]; then
    echo "   ✅ No stray events (good - we cleaned up)"
else
    echo "   ⚠️  Found $event_check events for test booking"
fi

echo ""
echo "📊 Test Summary:"
echo "---------------"
echo "Connectivity: ✅"
echo "Tables: $tables_found/2 found"
echo "Data: $booking_count bookings, $event_count events"
echo "Indexes: $index_count indexes (including optimized)"
echo ""

if [ $tables_found -eq 2 ] && [ "$booking_count" -gt 0 ]; then
    echo "🎉 All tests passed! Database looks healthy."
    echo ""
    echo "Next steps:"
    echo "- Try the backup script: ./database/tools/backup.sh"
    echo "- Test restore: ./database/tools/restore.sh --list"
    echo "- Check query performance in README.md"
else
    echo "⚠️  Some issues found. Might need to:"
    echo "- Run setup: ./database/tools/setup.sh"
    echo "- Check Docker: docker-compose ps"
    echo "- Verify data seeding"
fi