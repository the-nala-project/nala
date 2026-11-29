Here is a complete, copy-pasteable shell script (run_sql_batch.sh) that finds all *.sql files under /Users/bj/nala-project, executes them sequentially using the psql binary bundled inside pgAdmin 4, and writes only exceptions to a log file.
Because you are already authenticated or managing your connection context (such as via a .pgpass file, Azure AD token, or active session variables), the script relies on standard PostgreSQL environment variables or defaults without hardcoding passwords.

1. Save the Script

Save this as /Users/bj/nala-project/run_sql_batch.sh:
bash
#!/usr/bin/env bash
set -u

# --- Configuration ---
SEARCH_DIR="/Users/bj/nala-project"
LOG_FILE="/Users/bj/nala-project/exceptions.log"

# Add pgAdmin 4's bundled psql to PATH (fallback if psql isn't already installed globally)
export PATH="/Applications/pgAdmin 4.app/Contents/SharedSupport:$PATH"

# Azure PostgreSQL connection settings (uncomment/set if not already exported in your shell)
# export PGHOST="://azure.com"
# export PGPORT="5432"
# export PGDATABASE="your_database"
# export PGUSER="your_owner_user"
export PGSSLMODE="${PGSSLMODE:-require}"

# --- Execution ---
if ! command -v psql >/dev/null 2>&1; then
  echo "Error: psql not found. Ensure pgAdmin 4 is in /Applications or install libpq."
  exit 1
fi

> "$LOG_FILE"
echo "Starting batch run at $(date)..."

total=0
failed=0

while IFS= read -r -d '' file; do
  ((total++))

  # Run silently (-q), ignore ~/.psqlrc (-X), continue on error (ON_ERROR_STOP=0),
  # discard standard output (>/dev/null), and capture only stderr (2>&1)
  ERR=$(psql -v ON_ERROR_STOP=0 -q -X -f "$file" 2>&1 >/dev/null)

  if [ -n "$ERR" ]; then
    ((failed++))
    {
      echo "=========================================="
      echo "FILE: $file"
      echo "TIME: $(date '+%Y-%m-%d %H:%M:%S')"
      echo "------------------------------------------"
      echo "$ERR"
      echo ""
    } >> "$LOG_FILE"
  fi
done < <(find "$SEARCH_DIR" -type f -name "*.sql" -print0 | sort -z)

echo "Completed: $total scripts run | $failed scripts with exceptions."
echo "Exceptions saved to: $LOG_FILE"
Use code with caution.

2. Make It Executable and Run

Open your macOS Terminal and run:
bash
chmod +x /Users/bj/nala-project/run_sql_batch.sh
/Users/bj/nala-project/run_sql_batch.sh
Use code with caution.

Key Details

• Safe Filename Handling (-print0 / sort -z): Safely processes .sql paths even if folder or file names contain spaces, while sorting them alphabetically.
• Owner & Connection Context: Uses PGSSLMODE=require (standard for Azure PostgreSQL) and inherits your active PGHOST, PGDATABASE, PGUSER, or ~/.pgpass credentials.
• Clean Exception Output: Discards stdout (CREATE TABLE, ALTER TABLE, GRANT, etc.) and captures stderr (ERROR:, FATAL:, and NOTICE: warnings if emitted) grouped by file path in exceptions.log.
Would you like to filter out PostgreSQL NOTICE messages (like "relation already exists, skipping") so exceptions.log strictly captures hard ERRORs, or do you need to pass specific Azure connection parameters inline?
