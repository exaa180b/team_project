# Save a copy of the data in our tables (the public schema) to backup_recovery/backup.sql.
cd "$(dirname "$0")/.."
source .env

pg_dump "$DATABASE_URL" --data-only --schema=public --no-owner --no-acl -f backup_recovery/backup.sql

echo "Backup saved to backup_recovery/backup.sql"