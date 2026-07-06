#!/bin/bash

# Hotel database backup script
# Creates compressed PostgreSQL backups with timestamps
# I wrote this for the DevOps assessment project

set -euo pipefail

# Configuration - can override with environment variables
DB_HOST="${DB_HOST:-localhost}"
DB_PORT="${DB_PORT:-5433}"
DB_NAME="${DB_NAME:-hotel_bookings}"
DB_USER="${DB_USER:-hoteladmin}"
DB_PASSWORD="${DB_PASSWORD:-hotelpass123}"
BACKUP_DIR="${BACKUP_DIR:-./backups}"
RETENTION_DAYS="${RETENTION_DAYS:-30}"  # Keep backups for a month

# Colors for better output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Logging functions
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

# Check if we have the tools we need
check_dependencies() {
    local missing=()
    
    for tool in pg_dump gzip; do
        if ! command -v "$tool" &> /dev/null; then
            missing+=("$tool")
        fi
    done
    
    if [[ ${#missing[@]} -gt 0 ]]; then
        log_error "Missing tools: ${missing[*]}"
        log_error "Install PostgreSQL client tools: sudo apt-get install postgresql-client"
        exit 1
    fi
}

# Make sure backup directory exists
setup_backup_dir() {
    if [[ ! -d "$BACKUP_DIR" ]]; then
        log_info "Creating backup directory: $BACKUP_DIR"
        mkdir -p "$BACKUP_DIR"
    fi
}

# Test database connection
test_connection() {
    log_info "Testing connection to database..."
    export PGPASSWORD="$DB_PASSWORD"
    
    if ! pg_isready -h "$DB_HOST" -p "$DB_PORT" -U "$DB_USER" &> /dev/null; then
        log_error "Can't connect to database at $DB_HOST:$DB_PORT"
        log_error "Make sure the database is running and accessible"
        exit 1
    fi
    
    log_success "Database connection successful"
}

# Show database stats before backup
show_stats() {
    log_info "Database statistics:"
    export PGPASSWORD="$DB_PASSWORD"
    
    psql -h "$DB_HOST" -p "$DB_PORT" -U "$DB_USER" -d "$DB_NAME" -c "
        SELECT 'hotel_bookings' as table, COUNT(*) as records FROM hotel_bookings
        UNION ALL
        SELECT 'booking_events' as table, COUNT(*) as records FROM booking_events
        UNION ALL  
        SELECT 'organizations' as table, COUNT(*) as records FROM organizations
        UNION ALL
        SELECT 'hotels' as table, COUNT(*) as records FROM hotels;
    " -t || log_warning "Couldn't get statistics"
}

# Create the backup
create_backup() {
    local timestamp=$(date +"%Y%m%d_%H%M%S")
    local backup_file="$BACKUP_DIR/hotel_db_${timestamp}.sql"
    local compressed_file="${backup_file}.gz"
    
    log_info "Creating backup: $(basename "$backup_file")"
    export PGPASSWORD="$DB_PASSWORD"
    
    # Create the backup
    if pg_dump \
        --host="$DB_HOST" \
        --port="$DB_PORT" \
        --username="$DB_USER" \
        --dbname="$DB_NAME" \
        --no-password \
        --verbose \
        --clean \
        --if-exists \
        --create \
        --format=plain \
        --encoding=UTF8 \
        --no-tablespaces \
        --no-unlogged-table-data \
        > "$backup_file" 2>/tmp/backup_error.log; then
        
        # Compress it
        log_info "Compressing backup..."
        if gzip "$backup_file"; then
            log_success "Backup created: $(basename "$compressed_file")"
            
            # Show file size
            local size=$(du -h "$compressed_file" | cut -f1)
            log_info "Backup size: $size"
            
            echo "$compressed_file"
        else
            log_error "Failed to compress backup"
            rm -f "$backup_file"
            exit 1
        fi
    else
        log_error "Backup failed"
        echo "Error details:"
        cat /tmp/backup_error.log
        rm -f "$backup_file"
        exit 1
    fi
}

# Create metadata file
create_metadata() {
    local backup_file="$1"
    local metadata_file="${backup_file%.gz}.json"
    
    log_info "Creating metadata..."
    export PGPASSWORD="$DB_PASSWORD"
    
    # Get some stats for the metadata
    local bookings=$(psql -h "$DB_HOST" -p "$DB_PORT" -U "$DB_USER" -d "$DB_NAME" -tAc "SELECT COUNT(*) FROM hotel_bookings;" 2>/dev/null || echo "0")
    local events=$(psql -h "$DB_HOST" -p "$DB_PORT" -U "$DB_USER" -d "$DB_NAME" -tAc "SELECT COUNT(*) FROM booking_events;" 2>/dev/null || echo "0")
    
    cat > "$metadata_file" << EOF
{
    "backup_file": "$(basename "$backup_file")",
    "database": "$DB_NAME",
    "host": "$DB_HOST",
    "port": $DB_PORT,
    "user": "$DB_USER",
    "created_at": "$(date -u '+%Y-%m-%dT%H:%M:%S.%3NZ')",
    "records": {
        "bookings": $bookings,
        "events": $events
    },
    "postgresql_version": "$(pg_dump --version | head -n1 | cut -d' ' -f3)"
}
EOF
    
    log_success "Metadata created: $(basename "$metadata_file")"
}

# Clean up old backups
cleanup_old_backups() {
    log_info "Cleaning up backups older than $RETENTION_DAYS days..."
    
    local deleted=0
    while IFS= read -r -d '' file; do
        rm -f "$file"
        deleted=$((deleted + 1))
        log_info "Deleted old backup: $(basename "$file")"
    done < <(find "$BACKUP_DIR" -name "hotel_db_*.sql.gz" -type f -mtime +$RETENTION_DAYS -print0 2>/dev/null)
    
    if [[ $deleted -eq 0 ]]; then
        log_info "No old backups to clean up"
    else
        log_success "Cleaned up $deleted old backup(s)"
    fi
}

# Main backup process
main() {
    log_info "Starting hotel database backup"
    log_info "Target: $DB_USER@$DB_HOST:$DB_PORT/$DB_NAME"
    
    check_dependencies
    setup_backup_dir
    test_connection
    show_stats
    
    local backup_file=$(create_backup)
    create_metadata "$backup_file"
    cleanup_old_backups
    
    log_success "Backup completed successfully!"
    log_info "Backup file: $backup_file"
}

# Show help
show_help() {
    cat << EOF
Hotel Database Backup Script

Usage: $0 [OPTIONS]

Options:
    -h, --help          Show this help
    --host HOST         Database host (default: localhost)
    --port PORT         Database port (default: 5433)  
    --database NAME     Database name (default: hotel_bookings)
    --user USER         Database user (default: hoteladmin)
    --password PASS     Database password (default: hotelpass123)
    --backup-dir DIR    Backup directory (default: ./backups)
    --retention DAYS    Days to keep backups (default: 30)

Examples:
    # Basic backup
    $0
    
    # Custom database
    $0 --host localhost --port 5433 --database hotel_bookings
    
    # With environment variables
    export DB_HOST=localhost
    export DB_PORT=5433
    $0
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
        --backup-dir)
            BACKUP_DIR="$2"
            shift 2
            ;;
        --retention)
            RETENTION_DAYS="$2"
            shift 2
            ;;
        *)
            log_error "Unknown option: $1"
            show_help
            exit 1
            ;;
    esac
done

# Run the backup
main