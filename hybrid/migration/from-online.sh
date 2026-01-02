#!/bin/bash

# Migration Script: Online → Hybrid
# Migrates data and configuration from online license system to hybrid system

set -e  # Exit on error

COLOR_GREEN='\033[0;32m'
COLOR_YELLOW='\033[1;33m'
COLOR_RED='\033[0;31m'
COLOR_BLUE='\033[0;34m'
COLOR_RESET='\033[0m'

echo -e "${COLOR_BLUE}🔄 License System Migration: Online → Hybrid${COLOR_RESET}"
echo ""

# Configuration
ONLINE_DIR="../online"
HYBRID_DIR="../hybrid"
ONLINE_DB="${ONLINE_DIR}/database/licenses.db"
HYBRID_DB="${HYBRID_DIR}/shared/database/licenses.db"
BACKUP_DIR="./backups/$(date +%Y%m%d_%H%M%S)"

# Functions
log_info() {
    echo -e "${COLOR_BLUE}ℹ️  $1${COLOR_RESET}"
}

log_success() {
    echo -e "${COLOR_GREEN}✅ $1${COLOR_RESET}"
}

log_warning() {
    echo -e "${COLOR_YELLOW}⚠️  $1${COLOR_RESET}"
}

log_error() {
    echo -e "${COLOR_RED}❌ $1${COLOR_RESET}"
}

# Step 1: Pre-migration checks
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "Step 1: Pre-migration Checks"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

# Check if online database exists
if [ ! -f "$ONLINE_DB" ]; then
    log_error "Online database not found at: $ONLINE_DB"
    echo "Please ensure the online system is set up correctly."
    exit 1
fi
log_success "Online database found"

# Check if hybrid directory exists
if [ ! -d "$HYBRID_DIR" ]; then
    log_error "Hybrid directory not found at: $HYBRID_DIR"
    echo "Please ensure the hybrid system is set up correctly."
    exit 1
fi
log_success "Hybrid directory found"

# Check if sqlite3 is installed
if ! command -v sqlite3 &> /dev/null; then
    log_error "sqlite3 command not found"
    echo "Please install SQLite3: brew install sqlite (macOS) or apt-get install sqlite3 (Linux)"
    exit 1
fi
log_success "SQLite3 available"

echo ""

# Step 2: Create backup
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "Step 2: Creating Backup"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

mkdir -p "$BACKUP_DIR"
cp "$ONLINE_DB" "$BACKUP_DIR/online_licenses.db"
log_success "Backup created at: $BACKUP_DIR"

# If hybrid DB already exists, back it up too
if [ -f "$HYBRID_DB" ]; then
    cp "$HYBRID_DB" "$BACKUP_DIR/hybrid_licenses.db.before"
    log_info "Existing hybrid database backed up"
fi

echo ""

# Step 3: Initialize hybrid database
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "Step 3: Initializing Hybrid Database"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

# Create hybrid database directory if it doesn't exist
mkdir -p "$(dirname "$HYBRID_DB")"

# Initialize with hybrid schema
if [ -f "${HYBRID_DIR}/shared/database/schema.sql" ]; then
    sqlite3 "$HYBRID_DB" < "${HYBRID_DIR}/shared/database/schema.sql"
    log_success "Hybrid database schema initialized"
else
    log_error "Hybrid schema file not found"
    exit 1
fi

echo ""

# Step 4: Migrate data
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "Step 4: Migrating Data"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

log_info "Attaching online database..."

# Use sqlite3 to migrate data
sqlite3 "$HYBRID_DB" <<EOF
-- Attach online database
ATTACH DATABASE '$ONLINE_DB' AS online_db;

-- Migrate users
INSERT OR IGNORE INTO users (user_id, email, password_hash, created_at, last_login, is_active, role)
SELECT user_id, email, password_hash, created_at, last_login, is_active, role
FROM online_db.users;

-- Migrate subscriptions
INSERT OR IGNORE INTO subscriptions (subscription_id, user_id, plan_type, status, start_date, end_date, payment_method, payment_id)
SELECT subscription_id, user_id, plan_type, status, start_date, end_date, payment_method, payment_id
FROM online_db.subscriptions;

-- Migrate licenses
INSERT OR IGNORE INTO licenses (license_id, subscription_id, client_id, activated_at, last_validated, validation_count, is_active)
SELECT license_id, subscription_id, client_id, activated_at, last_validated, validation_count, is_active
FROM online_db.licenses;

-- Migrate login attempts
INSERT OR IGNORE INTO login_attempts (id, email, attempt_time, success, ip_address, user_agent, failure_reason)
SELECT id, email, attempt_time, success, ip_address, user_agent, failure_reason
FROM online_db.login_attempts;

-- Detach online database
DETACH DATABASE online_db;
EOF

log_success "Core data migrated"

echo ""

# Step 5: Initialize hybrid-specific tables
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "Step 5: Initializing Hybrid-Specific Features"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

sqlite3 "$HYBRID_DB" <<EOF
-- Initialize plan features
INSERT OR IGNORE INTO plan_features (plan_type, feature_key, feature_value) VALUES
  ('free', 'max_licenses', '1'),
  ('free', 'api_rate_limit', '100'),
  ('free', 'support_level', 'community'),
  ('free', 'feature_advanced_api', 'false'),
  ('free', 'feature_priority_support', 'false'),
  ('free', 'feature_custom_integrations', 'false'),

  ('premium_monthly', 'max_licenses', '5'),
  ('premium_monthly', 'api_rate_limit', '1000'),
  ('premium_monthly', 'support_level', 'priority'),
  ('premium_monthly', 'feature_advanced_api', 'true'),
  ('premium_monthly', 'feature_priority_support', 'true'),
  ('premium_monthly', 'feature_custom_integrations', 'true'),

  ('enterprise_monthly', 'max_licenses', '999999'),
  ('enterprise_monthly', 'api_rate_limit', '10000'),
  ('enterprise_monthly', 'support_level', 'dedicated'),
  ('enterprise_monthly', 'feature_advanced_api', 'true'),
  ('enterprise_monthly', 'feature_priority_support', 'true'),
  ('enterprise_monthly', 'feature_custom_integrations', 'true');

-- Initialize service health records
INSERT OR IGNORE INTO service_health (service_name, status, response_time_ms, last_check, details) VALUES
  ('api-gateway', 'unknown', 0, datetime('now'), '{}'),
  ('auth-service', 'unknown', 0, datetime('now'), '{}'),
  ('admin-service', 'unknown', 0, datetime('now'), '{}');

-- Create initial audit log entry
INSERT INTO audit_logs (user_id, action, service_name, status, details, timestamp)
VALUES (NULL, 'migration_from_online', 'migration-tool', 'success', '{"version":"1.0.0"}', datetime('now'));
EOF

log_success "Hybrid-specific tables initialized"

echo ""

# Step 6: Verify migration
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "Step 6: Verifying Migration"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

# Count records
ONLINE_USERS=$(sqlite3 "$ONLINE_DB" "SELECT COUNT(*) FROM users;")
HYBRID_USERS=$(sqlite3 "$HYBRID_DB" "SELECT COUNT(*) FROM users;")

ONLINE_LICENSES=$(sqlite3 "$ONLINE_DB" "SELECT COUNT(*) FROM licenses;")
HYBRID_LICENSES=$(sqlite3 "$HYBRID_DB" "SELECT COUNT(*) FROM licenses;")

ONLINE_SUBSCRIPTIONS=$(sqlite3 "$ONLINE_DB" "SELECT COUNT(*) FROM subscriptions;")
HYBRID_SUBSCRIPTIONS=$(sqlite3 "$HYBRID_DB" "SELECT COUNT(*) FROM subscriptions;")

echo "Migration Summary:"
echo "  Users:         ${ONLINE_USERS} → ${HYBRID_USERS}"
echo "  Licenses:      ${ONLINE_LICENSES} → ${HYBRID_LICENSES}"
echo "  Subscriptions: ${ONLINE_SUBSCRIPTIONS} → ${HYBRID_SUBSCRIPTIONS}"

if [ "$ONLINE_USERS" -eq "$HYBRID_USERS" ] && \
   [ "$ONLINE_LICENSES" -eq "$HYBRID_LICENSES" ] && \
   [ "$ONLINE_SUBSCRIPTIONS" -eq "$HYBRID_SUBSCRIPTIONS" ]; then
    log_success "Migration verification passed"
else
    log_warning "Record counts don't match - please verify manually"
fi

echo ""

# Step 7: Post-migration steps
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "Step 7: Post-Migration Instructions"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

echo ""
log_success "Migration complete!"
echo ""
echo "Next steps:"
echo "  1. Review the migration summary above"
echo "  2. Start the hybrid services:"
echo "     cd $HYBRID_DIR && docker-compose up -d"
echo "  3. Test the API Gateway:"
echo "     curl http://localhost:3000/health"
echo "  4. Test authentication with existing credentials"
echo "  5. Monitor the services:"
echo "     docker-compose logs -f"
echo ""
echo "Backup location: $BACKUP_DIR"
echo ""
log_info "For detailed migration guide, see: migration/from-online.md"
echo ""
