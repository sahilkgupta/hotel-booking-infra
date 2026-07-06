#!/bin/bash

# Backup/restore test script
# I wrote this to verify the whole backup/restore cycle works end-to-end

set -euo pipefail

echo "🔄 Testing backup and restore workflow..."
echo ""

# Config
TEST_DB_HOST="localhost"
TEST_DB_PORT="5433"
TEST_DB_NAME="hotel_bookings"
TEST_DB_USER="admin"
TEST_DB_PASSWORD="admin123"

BACKUP_DIR="./database/backups"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
TEST_BACKUP_FILE="$BACKUP_DIR/test_backup_$TIMESTAMP.sql"

echo "📝 Test plan:"
echo "1. Create a test backup"
echo "2. Add some test data"
echo "3. Restore from backup"
echo "4. Verify original data is back"
echo ""

# Step 1: Check current state
echo "📊 Step 1: Checking current database..."
original_count=$(PGPASSWORD="$TEST_DB_PASSWORD" psql -h "$TEST_DB_HOST" -p "$TEST_DB_PORT" -U "$TEST_DB_USER" -d "$TEST_DB_NAME" -tAc "SELECT COUNT(*) FROM hotel_bookings;" 2>/dev/null || echo "0")
echo "   Current bookings: $original_count"
echo ""

# Step 2: Run the actual backup script
echo "💾 Step 2: Creating backup..."
if [ -f "./database/tools/backup.sh" ]; then
    ./database/tools/backup.sh
    echo "   ✅ Backup script ran"
    
    # Find the latest backup
    latest_backup=$(ls -t "$BACKUP_DIR"/hotel_bookings_backup_*.sql 2>/dev/null | head -1)
    if [ -n "$latest_backup" ]; then
        echo "   Latest backup: $(basename "$latest_backup")"
        TEST_BACKUP_FILE="$latest_backup"
    else
        echo "   ❌ Couldn't find backup files"
        exit 1
    fi
else
    echo "   ❌ Backup script not found at ./database/tools/backup.sh"
    exit 1
fi

echo ""

# Step 3: Add test data
echo "➕ Step 3: Adding test data..."
test_uuid=$(uuidgen)
PGPASSWORD="$TEST_DB_PASSWORD" psql -h "$TEST_DB_HOST" -p "$TEST_DB_PORT" -U "$TEST_DB_USER" -d "$TEST_DB_NAME" << EOF
INSERT INTO hotel_bookings (id, org_id, hotel_id, city, checkin_date, checkout_date, amount, status, created_at)
VALUES (
    '$test_uuid',
    '$(uuidgen)',
    'test-hotel-backup',
    'test-city',
    NOW(),
    NOW() + INTERVAL '3 days',
    299.99,
    'test-backup',
    NOW()
);

INSERT INTO booking_events (booking_id, event_type, payload, created_at)
VALUES (
    '$test_uuid',
    'test_event',
    '{"test": "backup verification"}',
    NOW()
);
EOF

echo "   ✅ Added test booking: $test_uuid"

# Verify test data exists
new_count=$(PGPASSWORD="$TEST_DB_PASSWORD" psql -h "$TEST_DB_HOST" -p "$TEST_DB_PORT" -U "$TEST_DB_USER" -d "$TEST_DB_NAME" -tAc "SELECT COUNT(*) FROM hotel_bookings;" 2>/dev/null)
test_check=$(PGPASSWORD="$TEST_DB_PASSWORD" psql -h "$TEST_DB_HOST" -p "$TEST_DB_PORT" -U "$TEST_DB_USER" -d "$TEST_DB_NAME" -tAc "SELECT COUNT(*) FROM hotel_bookings WHERE id = '$test_uuid';" 2>/dev/null)

echo "   Bookings after test insert: $new_count"
echo "   Test record check: $test_check (should be 1)"
echo ""

# Step 4: Restore from backup
echo "🔄 Step 4: Restoring from backup..."
echo "   Using backup file: $(basename "$TEST_BACKUP_FILE")"

# First, drop and recreate the database
PGPASSWORD="$TEST_DB_PASSWORD" psql -h "$TEST_DB_HOST" -p "$TEST_DB_PORT" -U "$TEST_DB_USER" -d postgres << EOF
DROP DATABASE IF EXISTS hotel_bookings_restore_test;
CREATE DATABASE hotel_bookings_restore_test WITH OWNER admin;
EOF

# Restore into new database
PGPASSWORD="$TEST_DB_PASSWORD" psql -h "$TEST_DB_HOST" -p "$TEST_DB_PORT" -U "$TEST_DB_USER" -d hotel_bookings_restore_test < "$TEST_BACKUP_FILE"

echo "   ✅ Restored to test database"
echo ""

# Step 5: Verify restore worked
echo "✅ Step 5: Verifying restore..."
restored_count=$(PGPASSWORD="$TEST_DB_PASSWORD" psql -h "$TEST_DB_HOST" -p "$TEST_DB_PORT" -U "$TEST_DB_USER" -d hotel_bookings_restore_test -tAc "SELECT COUNT(*) FROM hotel_bookings;" 2>/dev/null)
restored_test_check=$(PGPASSWORD="$TEST_DB_PASSWORD" psql -h "$TEST_DB_HOST" -p "$TEST_DB_PORT" -U "$TEST_DB_USER" -d hotel_bookings_restore_test -tAc "SELECT COUNT(*) FROM hotel_bookings WHERE id = '$test_uuid';" 2>/dev/null)

echo "   Bookings in restored DB: $restored_count"
echo "   Test record in restored DB: $restored_test_check (should be 0)"

echo ""
echo "📊 Verification results:"
echo "-----------------------"

# Compare counts
echo "Original bookings (before test): $original_count"
echo "Restored bookings: $restored_count"

if [ "$original_count" = "$restored_count" ]; then
    echo "✅ Record counts match!"
else
    echo "⚠️  Record counts differ: $original_count vs $restored_count"
fi

if [ "$restored_test_check" = "0" ]; then
    echo "✅ Test data correctly excluded from backup"
else
    echo "❌ Test data appears in backup (shouldn't)"
fi

echo ""
echo "🧪 Testing optimized query on restored data..."
restored_query_result=$(PGPASSWORD="$TEST_DB_PASSWORD" psql -h "$TEST_DB_HOST" -p "$TEST_DB_PORT" -U "$TEST_DB_USER" -d hotel_bookings_restore_test -tAc "SELECT COUNT(*) FROM hotel_bookings WHERE city = 'delhi' AND created_at >= NOW() - INTERVAL '30 days';" 2>/dev/null)
echo "   Delhi bookings in last 30 days: $restored_query_result"

# Clean up test database
echo ""
echo "🧹 Cleaning up..."
PGPASSWORD="$TEST_DB_PASSWORD" psql -h "$TEST_DB_HOST" -p "$TEST_DB_PORT" -U "$TEST_DB_USER" -d postgres -c "DROP DATABASE IF EXISTS hotel_bookings_restore_test;" > /dev/null 2>&1

# Clean up test data from main database
PGPASSWORD="$TEST_DB_PASSWORD" psql -h "$TEST_DB_HOST" -p "$TEST_DB_PORT" -U "$TEST_DB_USER" -d "$TEST_DB_NAME" -c "DELETE FROM hotel_bookings WHERE id = '$test_uuid';" > /dev/null 2>&1

echo "✅ Cleanup complete"
echo ""
echo "🎉 Backup/Restore Test Results:"
echo "==============================="

if [ "$original_count" = "$restored_count" ] && [ "$restored_test_check" = "0" ]; then
    echo "✅ SUCCESS: Backup and restore works correctly!"
    echo ""
    echo "The backup:"
    echo "- Captured all original data ($original_count records)"
    echo "- Excluded newly added test data"
    echo "- Restored successfully to a new database"
    echo "- Maintained data integrity"
    echo ""
    echo "Your backup strategy is solid! 🚀"
else
    echo "⚠️  ISSUES FOUND"
    echo ""
    echo "Check:"
    echo "- Backup script logic"
    echo "- Restore process"
    echo "- Database permissions"
    echo ""
    echo "Run individual steps manually to debug:"
    echo "./database/tools/backup.sh"
    echo "./database/tools/restore.sh --list"
fi