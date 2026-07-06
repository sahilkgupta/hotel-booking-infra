#!/bin/bash

# Hotel database restore script
# Restores PostgreSQL backups created with the backup script
# I wrote this for testing and disaster recovery

set -euo pipefail

# Configuration
DB_HOST="${DB_HOST:-localhost}"
DB_PORT="${DB_PORT:-5433}"
DB_NAME="${DB_NAME:-hotel_bookings}"
DB_USER="${DB_USER:-hoteladmin}"
DB_PASSWORD="${DB_PASSWORD:-hotelpass123}"
BACKUP_DIR="${BACKUP_DIR:-./backups}"
BACKUP_FILE=""
FORCE_RESTORE=false
CREATE_DB=false
FRESH_DB=false

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# Logging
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

# Check tools
check_dependencies() {
    local missing=()
    
    for tool in psql gunzip; do
        if ! command -v "$tool" &> /dev/null; then
            missing+=("$tool")
        fi
    done
    
    if [[ ${#missing[@]} -gt 0 ]]; then
        log_error "Missing tools: ${missing[*]}"
        log_error "Install PostgreSQL client tools"
        exit 1
    fi
}

# Test connection
test_connection() {
    log_info "Testing database server connection..."
    export PGPASSWORD="$DB_PASSWORD"
    
    if ! pg_isready -h "$DB_HOST" -p "$DB_PORT" -U "$DB_USER" &> /dev/null; then
        log_error "Can't connect to database server"
        log_error "Make sure PostgreSQL is running on $DB_HOST:$DB_PORT"
        exit 1
    fi
    
    log_success "Database server connection successful"
}

# List available backups
list_backups() {
    log_info "Available backups in $BACKUP_DIR:"
    
    if [[ ! -d "$BACKUP_DIR" ]]; then
        log_error "Backup directory doesn't exist: $BACKUP_DIR"
        exit 1
    fi
    
    local backups=()
    while IFS= read -r -d '' file; do
        backups+=("$file")
    done < <(find "$BACKUP_DIR" -name "hotel_db_*.sql.gz" -type f -print0 2>/dev/null | sort -z -r)
    
    if [[ ${#backups[@]} -eq 0 ]]; then
        log_warning "No backup files found"
        return 1
    fi
    
    for i in "${!backups[@]}"; do
        local file="${backups[$i]}"
        local name=$(basename "$file")
        local size=$(du -h "$file" | cut -f1)
        local date=$(stat -c %y "$file" 2>/dev/null | cut -d' ' -f1,2 | cut -d'.' -f1 || echo "unknown")
        
        echo "  $((i+1)). $name ($size, $date)"
        
        # Show metadata if available
        local metadata="${file%.gz}.json"
        if [[ -f "$metadata" ]]; then
            local records=$(jq -r '.records.bookings // "?"' "$metadata" 2>/dev/null || echo "?")
            echo "       Contains $records booking records"
        fi
    done
    
    return 0
}

# Interactive backup selection
select_backup() {
    if ! list_backups; then
        exit 1
    fi
    
    echo
    read -p "Enter backup number to restore (or 'q' to quit): " choice
    
    if [[ "$choice" == "q" ]]; then
        log_info "Restore cancelled"
        exit 0
    fi
    
    if ! [[ "$choice" =~ ^[0-9]+$ ]]; then
        log_error "Invalid selection"
        exit 1
    fi
    
    local backups=()
    while IFS= read -r -d '' file; do
        backups+=("$file")
    done < <(find "$BACKUP_DIR" -name "hotel_db_*.sql.gz" -type f -print0 2>/dev/null | sort -z -r)
    
    local index=$((choice-1))
    if [[ $index -lt 0 || $index -ge ${#backups[@]} ]]; then
        log_error "Invalid backup number"
        exit 1
    fi
    
    BACKUP_FILE="${backups[$index]}"
}

# Validate backup file
validate_backup() {
    if [[ -z "$BACKUP_FILE" ]]; then
        log_error "No backup file specified"
        exit 1
    fi
    
    # Try to find it if given as name only
    if [[ ! -f "$BACKUP_FILE" ]]; then
        if [[ -f "$BACKUP_DIR/$BACKUP_FILE" ]]; then
            BACKUP_FILE="$BACKUP_DIR/$BACKUP_FILE"
        else
            log_error "Backup file not found: $BACKUP_FILE"
            exit 1
        fi
    fi
    
    # Test if file is valid gzip
    if [[ "$BACKUP_FILE" =~ \.gz$ ]]; then
        if ! gunzip -t "$BACKUP_FILE" &>/dev/null; then
            log_error "Backup file is corrupted: $BACKUP_FILE"
            exit 1
        fi
    fi
    
    log_success "Backup file validated: $(basename "$BACKUP_FILE")"
}

# Show backup info
show_backup_info() {
    local file="$1"
    local metadata="${file%.gz}.json"
    
    log_info "Backup information:"
    echo "  File: $(basename "$file")"
    echo "  Size: $(du -h "$file" | cut -f1)"
    echo "  Created: $(stat -c %y "$file" 2>/dev/null | cut -d'.' -f1 || echo "unknown")"
    
    if [[ -f "$metadata" ]]; then
        echo "  Database: $(jq -r '.database // "?"' "$metadata" 2>/dev/null)"
        echo "  Host: $(jq -r '.host // "?"' "$metadata" 2>/dev/null):$(jq -r '.port // "?"' "$metadata" 2>/dev/null)"
        echo "  Records: $(jq -r '.records.bookings // "?"' "$metadata" 2>/dev/null) bookings"
        echo "  Created at: $(jq -r '.created_at // "?"' "$metadata" 2>/dev/null)"
    fi
}

# Confirm restore
confirm_restore() {
    local file="$1"
    
    show_backup_info "$file"
    echo
    
    if [[ "$FRESH_DB" == "true" ]]; then
        log_warning "⚠️  This will DROP and recreate the database: $DB_NAME"
    else
        log_warning "⚠️  This will restore data into: $DB_NAME"
    fi
    
    echo "Target: $DB_USER@$DB_HOST:$DB_PORT/$DB_NAME"
    echo
    
    if [[ "$FORCE_RESTORE" == "true" ]]; then
        log_info "Force restore enabled, skipping confirmation"
        return 0
    fi
    
    read -p "Are you sure you want to continue? (yes/no): " confirm
    
    case "$confirm" in
        yes|YES|y|Y)
            return 0
            ;;
        *)
            log_info "Restore cancelled"
            exit 0
            ;;
    esac
}

# Check if database exists
db_exists() {
    export PGPASSWORD="$DB_PASSWORD"
    
    if psql -h "$DB_HOST" -p "$DB_PORT" -U "$DB_USER" -d postgres -tAc "SELECT 1 FROM pg_database WHERE datname='$DB_NAME'" | grep -q 1; then
        return 0
    else
        return 1
    fi
}

# Create fresh database
create_fresh_db() {
    log_info "Creating fresh database: $DB_NAME"
    export PGPASSWORD="$DB_PASSWORD"
    
    # Drop existing if it exists
    if db_exists; then
        log_info "Dropping existing database: $DB_NAME"
        psql -h "$DB_HOST" -p "$DB_PORT" -U "$DB_USER" -d postgres -c "DROP DATABASE IF EXISTS $DB_NAME;" &>/dev/null
    fi
    
    # Create new
    if psql -h "$DB_HOST" -p "$DB_PORT" -U "$DB_USER" -d postgres -c "CREATE DATABASE $DB_NAME;"; then
        log_success "Fresh database created"
    else
        log_error "Failed to create database"
        exit 1
    fi
}

# Setup schema before restore
setup_schema() {
    log_info "Setting up database schema..."
    export PGPASSWORD="$DB_PASSWORD"
    
    # Look for schema files
    local schema_dir="database/schemas/hotel"
    
    if [[ -d "$schema_dir" ]]; then
        for sql_file in "$schema_dir"/*.sql; do
            if [[ -f "$sql_file" ]]; then
                log_info "Running schema: $(basename "$sql_file")"
                if ! psql -h "$DB_HOST" -p "$DB_PORT" -U "$DB_USER" -d "$DB_NAME" -f "$sql_file" -v ON_ERROR_STOP=1 >/tmp/schema.log 2>&1; then
                    log_error "Schema setup failed"
                    tail -10 /tmp/schema.log
                    exit 1
                fi
            fi
        done
        log_success "Schema setup completed"
    else
        log_warning "No schema directory found, assuming backup includes schema"
    fi
}

# Perform restore
perform_restore() {
    local file="$1"
    
    log_info "Starting database restore..."
    export PGPASSWORD="$DB_PASSWORD"
    
    # Handle database creation
    if [[ "$FRESH_DB" == "true" ]]; then
        create_fresh_db
        setup_schema
    elif ! db_exists; then
        if [[ "$CREATE_DB" == "true" ]]; then
            create_fresh_db
            setup_schema
        else
            log_error "Database $DB_NAME doesn't exist. Use --create-db or --fresh-db"
            exit 1
        fi
    fi
    
    # Restore data
    log_info "Restoring data from backup..."
    local restore_cmd="psql -h $DB_HOST -p $DB_PORT -U $DB_USER -d $DB_NAME -v ON_ERROR_STOP=1"
    
    if [[ "$file" =~ \.gz$ ]]; then
        # Compressed backup
        if gunzip -c "$file" | $restore_cmd >/tmp/restore.log 2>&1; then
            log_success "Restore completed successfully"
        else
            log_error "Restore failed"
            echo "Last 20 lines of error log:"
            tail -20 /tmp/restore.log
            exit 1
        fi
    else
        # Uncompressed backup
        if $restore_cmd < "$file" >/tmp/restore.log 2>&1; then
            log_success "Restore completed successfully"
        else
            log_error "Restore failed"
            tail -20 /tmp/restore.log
            exit 1
        fi
    fi
}

# Verify restore
verify_restore() {
    log_info "Verifying restored database..."
    export PGPASSWORD="$DB_PASSWORD"
    
    # Test connection
    if ! psql -h "$DB_HOST" -p "$DB_PORT" -U "$DB_USER" -d "$DB_NAME" -c "SELECT 1;" &>/dev/null; then
        log_error "Can't connect to restored database"
        exit 1
    fi
    
    # Check record counts
    log_info "Record counts after restore:"
    psql -h "$DB_HOST" -p "$DB_PORT" -U "$DB_USER" -d "$DB_NAME" -c "
        SELECT 'bookings' as table, COUNT(*) as records FROM hotel_bookings
        UNION ALL
        SELECT 'events' as table, COUNT(*) as records FROM booking_events
        UNION ALL  
        SELECT 'organizations' as table, COUNT(*) as records FROM organizations
        UNION ALL
        SELECT 'hotels' as table, COUNT(*) as records FROM hotels;
    " -t || log_warning "Couldn't get record counts"
    
    # Test the optimized query
    log_info "Testing optimized query performance..."
    local result=$(psql -h "$DB_HOST" -p "$DB_PORT" -U "$DB_USER" -d "$DB_NAME" -tAc "
        SELECT COUNT(*) 
        FROM hotel_bookings 
        WHERE city = 'delhi' 
        AND created_at >= NOW() - INTERVAL '30 days';
    " 2>/dev/null || echo "0")
    
    log_success "Verification complete - Delhi bookings (last 30 days): $result"
}

# Main restore process
main() {
    log_info "Starting hotel database restore"
    log_info "Target: $DB_USER@$DB_HOST:$DB_PORT/$DB_NAME"
    
    check_dependencies
    test_connection
    
    # Select backup if not specified
    if [[ -z "$BACKUP_FILE" ]]; then
        select_backup
    fi
    
    validate_backup
    confirm_restore "$BACKUP_FILE"
    perform_restore "$BACKUP_FILE"
    verify_restore
    
    log_success "✅ Restore completed successfully!"
    log_info "Connect to database: psql -h $DB_HOST -p $DB_PORT -U $DB_USER -d $DB_NAME"
}

# Show help
show_help() {
    cat << EOF
Hotel Database Restore Script

Usage: $0 [OPTIONS] [BACKUP_FILE]

Options:
    -h, --help          Show this help
    -l, --list          List available backups
    -f, --force         Skip confirmation prompt
    -c, --create-db     Create database if it doesn't exist
    --fresh-db          Drop and recreate database (DESTRUCTIVE!)
    --host HOST         Database host (default: localhost)
    --port PORT         Database port (default: 5433)
    --database NAME     Database name (default: hotel_bookings)
    --user USER         Database user (default: hoteladmin)
    --password PASS     Database password (default: hotelpass123)
    --backup-dir DIR    Backup directory (default: ./backups)

Arguments:
    BACKUP_FILE         Backup file to restore (optional - shows menu)

Examples:
    # Interactive restore
    $0
    
    # Restore specific backup
    $0 hotel_db_20240101_120000.sql.gz
    
    # Fresh restore (drops existing)
    $0 --fresh-db hotel_db_20240101_120000.sql.gz
    
    # List backups only
    $0 --list
    
    # Force restore (no confirmation)
    $0 --force hotel_db_20240101_120000.sql.gz
EOF
}

# Parse arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        -h|--help)
            show_help
            exit 0
            ;;
        -l|--list)
            list_backups
            exit 0
            ;;
        -f|--force)
            FORCE_RESTORE=true
            shift
            ;;
        -c|--create-db)
            CREATE_DB=true
            shift
            ;;
        --fresh-db)
            FRESH_DB=true
            shift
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
        --backup-dir)
            BACKUP_DIR="$2"
            shift 2
            ;;
        -*)
            log_error "Unknown option: $1"
            show_help
            exit 1
            ;;
        *)
            if [[ -z "$BACKUP_FILE" ]]; then
                BACKUP_FILE="$1"
            else
                log_error "Multiple backup files specified"
                exit 1
            fi
            shift
            ;;
    esac
done

# Run restore
main