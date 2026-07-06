# Hotel Booking Infrastructure

This is my solution for the DevOps infrastructure assessment. Built this to demonstrate AWS architecture design with Terraform and database management skills.

## What's This About?

I needed to build a scalable hotel booking system infrastructure on AWS using:
- Terraform for infrastructure as code
- PostgreSQL for data storage
- Docker for local development
- GitHub Actions for CI/CD

The architecture follows a standard pattern:
```
Internet → Load Balancer → Container Service → Database
```

## Project Layout

```
hotel-booking-infra/
├── terraform/               # All the Terraform stuff
│   ├── modules/            # Reusable components
│   │   ├── networking/     # VPC, subnets, security groups
│   │   ├── compute/        # ECS clusters and services  
│   │   └── database/       # RDS PostgreSQL setup
│   ├── environments/       # Environment-specific configs
│   │   ├── staging/        # Dev/test environment
│   │   └── production/     # Live environment
├── database/               # Database schemas and scripts
│   ├── schemas/           # SQL migrations
│   ├── seeders/           # Test data
│   └── tools/             # Backup/restore utilities
├── local-dev/             # Docker setup for local work
└── .github/workflows/     # CI/CD pipelines
```

## Getting Started

### Prerequisites
You'll need these installed:
- Docker & Docker Compose
- Terraform (v1.0+)
- PostgreSQL client tools
- AWS CLI (for validation)

### Local Development

1. **Start the databases**:
   ```bash
   docker-compose up -d
   ```

2. **Set up the hotel booking database**:
   ```bash
   ./database/tools/setup.sh
   ```

3. **Run a backup test**:
   ```bash
   ./database/tools/backup.sh
   ./database/tools/restore.sh --list
   ```

### Infrastructure Validation

Check the Terraform configs:
```bash
# Validate everything
./scripts/check-terraform.sh

# Or manually per environment
cd terraform/environments/staging
terraform init -backend=false
terraform validate
terraform plan
```

## Database Design

For this assessment, I implemented a hotel booking system with these main tables:

**Bookings Table** (`hotel_bookings`):
- UUID primary keys for scalability  
- Organization and hotel references
- Date ranges and amounts
- Status tracking

**Events Table** (`booking_events`):  
- Event sourcing pattern
- JSON payloads for flexibility
- Audit trail for all booking changes

### Performance Optimization

Had to optimize this specific query:
```sql
SELECT org_id, status, COUNT(*), SUM(amount)
FROM hotel_bookings  
WHERE city = 'delhi'
  AND created_at >= NOW() - INTERVAL '30 days'
GROUP BY org_id, status;
```

Created a composite index that handles all the filtering and grouping:
```sql
CREATE INDEX idx_hotel_bookings_analytics 
ON hotel_bookings(city, created_at DESC, org_id, status);
```

This works well because:
- `city` is the most selective filter (gets us to Delhi records fast)
- `created_at DESC` helps with the date range and keeps recent records first
- Including `org_id` and `status` makes it a covering index for the GROUP BY

## Environment Configuration

I set up two environments with different resource sizing:

| Resource | Staging | Production |
|----------|---------|------------|
| RDS Instance | db.t3.micro | db.t3.large |
| Backup Retention | 7 days | 30 days |  
| Multi-AZ | No | Yes |
| Deletion Protection | No | Yes |
| ECS Tasks | 1 | 3 |

Makes sense to keep staging lightweight and production robust.

## CI/CD Pipeline

The GitHub Actions workflow handles:
- Terraform formatting and validation
- Plan generation for both environments
- Security scanning with Checkov
- Plan results posted to PR comments

Runs on every PR to make sure nothing breaks.

## Backup Strategy

Built scripts for database backup/restore:

**Creating backups**:
```bash
./database/tools/backup.sh
```

**Restoring** (interactive):
```bash
./database/tools/restore.sh
```

**Testing the whole process**:
```bash
./database/tools/test-backup-restore.sh
```

The backup script creates timestamped dumps with metadata. Restore script can work with any backup file and includes verification steps.

## Security Notes

- RDS is in private subnets only (no internet access)
- Security groups follow least privilege
- Database credentials use AWS Secrets Manager
- No hardcoded passwords anywhere in the code

## Sample Data

Generated realistic test data:
- 10 organizations 
- 25+ hotels across 5 Indian cities
- 150+ booking records with realistic amounts
- 200+ event records (payments, check-ins, etc.)

Data is weighted toward Delhi since that's what the optimization query focuses on.

## Verification Steps

After restoring a backup, you can verify it worked:

```bash
# Connect to the database
psql -h localhost -p 5433 -U admin -d hotel_bookings

# Check record counts
SELECT 
    'bookings' as table_name, COUNT(*) as records FROM hotel_bookings
UNION ALL
SELECT 
    'events' as table_name, COUNT(*) as records FROM booking_events;

# Test the optimized query
SELECT org_id, status, COUNT(*), SUM(amount)
FROM hotel_bookings
WHERE city = 'delhi'
  AND created_at >= NOW() - INTERVAL '30 days'
GROUP BY org_id, status;
```

## What I Learned

This project helped me understand:
- Terraform module design patterns
- PostgreSQL performance tuning
- Docker multi-service setups
- GitHub Actions workflow design
- Database backup/recovery procedures

The trickiest part was getting the index optimization right. Had to think about the query execution plan and make sure the index column order matched the WHERE and GROUP BY clauses.

## TODO / Future Improvements

If I were to extend this:
- Add monitoring with Prometheus/Grafana
- Set up automated testing with Terratest
- Implement blue/green deployments
- Add data retention policies
- Set up log aggregation

## Issues & Troubleshooting

**Database won't start**: Make sure Docker is running and ports 5432/5433 aren't in use.

**Terraform validation fails**: Check that you have the right version (1.0+) and AWS CLI configured.

**Backup script errors**: Verify PostgreSQL client tools are installed and database is accessible.

**Permission denied on scripts**: Run `chmod +x database/tools/*.sh scripts/*.sh`

## References

- [Terraform AWS Provider Docs](https://registry.terraform.io/providers/hashicorp/aws/latest/docs)
- [PostgreSQL Index Documentation](https://www.postgresql.org/docs/current/indexes.html)  
- [Docker Compose File Reference](https://docs.docker.com/compose/compose-file/)

Built this over a few evenings. Let me know if you have questions!