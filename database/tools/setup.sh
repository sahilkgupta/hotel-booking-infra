#!/bin/bash

# Setup script for the hotel bookings database
# Runs migrations and seeds test data
# I use this for local development and testing

set -euo pipefail

# Configuration
DB_HOST="${DB_HOST:-localhost}"
DB_PORT="${DB_PORT:-5433}"
DB_NAME="${DB_NAME:-hotel_bookings}"
DB_USER="${DB_USER:-hoteladmin}"
DB_PASSWORD="${DB_PASSWORD:-hotelpass123}"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

log_info() {
    echo -e "${BLUE}[$(date +'%Y-%m-%d %H:%M:%S')]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1" >&2
}

log_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

log_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

# Wait for database to be ready
wait_for_db() {
    log_info "Waiting for database to be ready..."
    
    local max_attempts=30
    local attempt=1
    export PGPASSWORD="$DB_PASSWORD"
    
    while [[ $attempt -le $max_attempts ]]; do
        if pg_isready -h "$DB_HOST" -p "$DB_PORT" -U "$DB_USER" &>/dev/null; then
            log_success "Database is ready"
            return 0
        fi
        
        log_info "Attempt $attempt/$max_attempts - waiting 5 seconds..."
        sleep 5
        attempt=$((attempt + 1))
    done
    
    log_error "Database didn't become ready after $max_attempts attempts"
    exit 1
}

# Check if database exists
check_db_exists() {
    export PGPASSWORD="$DB_PASSWORD"
    
    if psql -h "$DB_HOST" -p "$DB_PORT" -U "$DB_USER" -d postgres -tAc "SELECT 1 FROM pg_database WHERE datname='$DB_NAME'" | grep -q 1; then
        return 0
    else
        return 1
    fi
}

# Create database if needed
create_database() {
    log_info "Checking database: $DB_NAME"
    export PGPASSWORD="$DB_PASSWORD"
    
    if check_db_exists; then
        log_info "Database already exists"
    else
        log_info "Creating database: $DB_NAME"
        if psql -h "$DB_HOST" -p "$DB_PORT" -U "$DB_USER" -d postgres -c "CREATE DATABASE $DB_NAME;"; then
            log_success "Database created"
        else
            log_error "Failed to create database"
            exit 1
        fi
    fi
}

# Run migrations
run_migrations() {
    log_info "Running database migrations..."
    export PGPASSWORD="$DB_PASSWORD"
    
    local migration_dir="database/schemas/hotel"
    
    if [[ ! -d "$migration_dir" ]]; then
        log_error "Migration directory not found: $migration_dir"
        exit 1
    fi
    
    # Run migrations in order
    for sql_file in "$migration_dir"/*.sql; do
        if [[ -f "$sql_file" ]]; then
            local filename=$(basename "$sql_file")
            log_info "Running migration: $filename"
            
            if psql -h "$DB_HOST" -p "$DB_PORT" -U "$DB_USER" -d "$DB_NAME" -f "$sql_file" >/tmp/migration.log 2>&1; then
                log_success "Migration completed: $filename"
            else
                log_error "Migration failed: $filename"
                echo "Error details:"
                tail -10 /tmp/migration.log
                exit 1
            fi
        fi
    done
}

# Run seeders
run_seeders() {
    log_info "Running seed data..."
    export PGPASSWORD="$DB_PASSWORD"
    
    local seeder_dir="database/seeders/hotel"
    
    if [[ ! -d "$seeder_dir" ]]; then
        log_warning "Seeder directory not found: $seeder_dir"
        return 0
    fi
    
    # Run seeders in order
    for sql_file in "$seeder_dir"/*.sql; do
        if [[ -f "$sql_file" ]]; then
            local filename=$(basename "$sql_file")
            log_info "Running seeder: $filename"
            
            if psql -h "$DB_HOST" -p "$DB_PORT" -U "$DB_USER" -d "$DB_NAME" -f "$sql_file" >/tmp/seeder.log 2>&1; then
                log_success "Seeder completed: $filename"
            else
                log_error "Seeder failed: $filename"
                tail -10 /tmp/seeder.log
                exit 1
            fi
        fi
    done
}

# Verify setup
verify_setup() {
    log_info "Verifying database setup..."
    export PGPASSWORD="$DB_PASSWORD"
    
    # Test connection
    if ! psql -h "$DB_HOST" -p "$DB_PORT" -U "$DB_USER" -d "$DB_NAME" -c "SELECT 1;" &>/dev/null; then
        log_error "Can't connect to database"
        exit 1
    fi
    
    # Check tables
    log_info "Checking tables..."
    local tables=$(psql -h "$DB_HOST" -p "$DB_PORT" -U "$DB_USER" -d "$DB_NAME" -tAc "
        SELECT COUNT(*) 
        FROM information_schema.tables 
        WHERE table_schema = 'public';
    ")
    
    log_success "Found $tables tables"
    
    # Test the optimized query
    log_info "Testing optimized query..."
    local delhi_bookings=$(psql -h "$DB_HOST" -p "$DB_PORT" -U "$DB_USER" -d "$DB_NAME" -tAc "
        SELECT COUNT(*) 
        FROM hotel_bookings 
        WHERE city = 'delhi' 
        AND created_at >= NOW() - INTERVAL '30 days';
    " 2>/dev/null || echo "0")
    
    log_success "Setup verification complete"
    log_info "Delhi bookings (last 30 days): $delhi_bookings"
}

# Main setup
main() {
    log_info "Setting up hotel bookings database"
    log_info "Target: $DB_NAME on $DB_HOST:$DB_PORT"
    
    wait_for_db
    create_database
    run_migrations
    run_seeders
    verify_setup
    
    log_success "✅ Database setup completed successfully!"
    log_info "Connect with: psql -h $DB_HOST -p $DB_PORT -U $DB_USER -d $DB_NAME"
}

# Show help
show_help() {
    cat << EOF
Hotel Database Setup Script

Usage: $0 [OPTIONS]

Options:
    -h, --help          Show this help
    --host HOST         Database host (default: localhost)
    --port PORT         Database port (default: 5433)
    --database NAME     Database name (default: hotel_bookings)
    --user USER         Database user (default: hoteladmin)
    --password PASS     Database password (default: hotelpass123)
    --migrations-only   Run only migrations, skip seeders
    --seeders-only      Run only seeders, skip migrations

Examples:
    # Full setup
    $0
    
    # Setup with custom database
    $0 --host localhost --port 5433 --database hotel_bookings
    
    # Run only migrations
    $0 --migrations-only
EOF
}

# Parse arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        -h|--help)
            show_help
            exit 0
            ;;
        --host)
            DB_HOST="$2"
            shift 2
            ;;
        --port)
            DB_PORT="$2"
            shift 2
            ;;
        --database)
            DB_NAME="$2"
            shift 2
            ;;
        --user)
            DB_USER="$2"
            shift 2
            ;;
        --password)
            DB_PASSWORD="$2"
            shift 2
            ;;
        --migrations-only)
            run_seeders() { :; }  # Override to do nothing
            shift
            ;;
        --seeders-only)
            run_migrations() { :; }  # Override to do nothing
            shift
            ;;
        *)
            log_error "Unknown option: $1"
            show_help
            exit 1
            ;;
    esac
done

# Run setup
main