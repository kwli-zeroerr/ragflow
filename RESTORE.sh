#!/bin/bash
# RAGFlow Backup Restore Script
# This script restores a RAGFlow backup to a new server

set -e

# Colors for output
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration - MODIFY THESE FOR YOUR ENVIRONMENT
ES_USER="elastic"
ES_PASS="infini_rag_flow"
ES_CONTAINER="docker-es01-1"
ES_HOST="http://localhost:9200"

MYSQL_USER="root"
MYSQL_PASSWORD="infini_rag_flow"
MYSQL_CONTAINER="docker-mysql-1"
DB_NAME="rag_flow"

MINIO_CONTAINER="docker-minio-1"
MINIO_VOLUME="docker_minio_data"

INDEX_NAME="ragflow_1a54d3c4244e48c7991c7e0f796ca543"

# Get the directory where this script is located
BACKUP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

print_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

print_warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

print_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

print_step() {
    echo -e "${BLUE}[STEP]${NC} $1"
}

# Check if backup directory exists and has required files
check_backup() {
    print_step "Checking backup integrity..."
    
    if [ ! -d "$BACKUP_DIR/mysql" ]; then
        print_error "MySQL backup directory not found!"
        exit 1
    fi
    
    if [ ! -f "$BACKUP_DIR/mysql/ragflow-mysql.sql" ]; then
        print_error "MySQL backup file not found!"
        exit 1
    fi
    
    if [ ! -d "$BACKUP_DIR/elasticsearch" ]; then
        print_error "Elasticsearch backup directory not found!"
        exit 1
    fi
    
    if [ ! -f "$BACKUP_DIR/elasticsearch/es-data.json" ]; then
        print_error "Elasticsearch data file not found!"
        exit 1
    fi
    
    print_info "Backup integrity check passed ✓"
    echo ""
}

# Check if Docker containers are running
check_containers() {
    print_step "Checking Docker containers..."
    
    if ! docker ps --format '{{.Names}}' | grep -q "^${MYSQL_CONTAINER}$"; then
        print_error "MySQL container '${MYSQL_CONTAINER}' is not running!"
        exit 1
    fi
    
    if ! docker ps --format '{{.Names}}' | grep -q "^${ES_CONTAINER}$"; then
        print_error "Elasticsearch container '${ES_CONTAINER}' is not running!"
        exit 1
    fi
    
    print_info "All required containers are running ✓"
    echo ""
}

# Restore MySQL database
restore_mysql() {
    print_step "Restoring MySQL database..."
    
    print_info "Dropping existing database (if exists)..."
    docker exec -i ${MYSQL_CONTAINER} mysql -u${MYSQL_USER} -p${MYSQL_PASSWORD} \
        -e "DROP DATABASE IF EXISTS ${DB_NAME};" 2>/dev/null || true
    
    print_info "Creating database..."
    docker exec -i ${MYSQL_CONTAINER} mysql -u${MYSQL_USER} -p${MYSQL_PASSWORD} \
        -e "CREATE DATABASE IF NOT EXISTS ${DB_NAME} CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;"
    
    print_info "Importing database from backup..."
    docker exec -i ${MYSQL_CONTAINER} mysql -u${MYSQL_USER} -p${MYSQL_PASSWORD} ${DB_NAME} \
        < "$BACKUP_DIR/mysql/ragflow-mysql.sql"
    
    if [ $? -eq 0 ]; then
        print_info "MySQL database restored successfully ✓"
    else
        print_error "MySQL database restore failed!"
        exit 1
    fi
    echo ""
}

# Convert Elasticsearch search results to bulk format
convert_es_to_bulk() {
    print_info Converting Elasticsearch data to bulk format...
    
    BULK_FILE="$BACKUP_DIR/elasticsearch/es-data-bulk.json"
    > "$BULK_FILE"  # Clear/create file
    
    # Use Python to properly parse JSON and convert to bulk format
    INDEX_NAME="${INDEX_NAME}" BULK_FILE="${BULK_FILE}" BACKUP_DIR="${BACKUP_DIR}" python3 << PYCONVERT
import json
import sys
import os

index_name = os.environ.get('INDEX_NAME', 'ragflow_1a54d3c4244e48c7991c7e0f796ca543')
bulk_file = os.environ.get('BULK_FILE')
backup_dir = os.environ.get('BACKUP_DIR')
data_file = os.path.join(backup_dir, 'elasticsearch', 'es-data.json')

try:
    with open(data_file, 'r', encoding='utf-8') as f, open(bulk_file, 'w', encoding='utf-8') as out:
        line_count = 0
        error_count = 0
        
        for line_num, line in enumerate(f, 1):
            line = line.strip()
            if not line:
                continue
            
            try:
                # Parse the JSON line
                doc = json.loads(line)
                
                # Extract _id and _source
                doc_id = doc.get('_id', '')
                source = doc.get('_source', {})
                
                if doc_id and source:
                    # Write action line
                    action = json.dumps({"index": {"_index": index_name, "_id": doc_id}})
                    out.write(action + "
")
                    
                    # Write source line (as JSON)
                    source_json = json.dumps(source, ensure_ascii=False)
                    out.write(source_json + "
")
                    
                    line_count += 1
                else:
                    error_count += 1
            except json.JSONDecodeError as e:
                error_count += 1
                print(f'Error parsing line {line_num}: {e}', file=sys.stderr)
                continue
        
        print(f'Converted {line_count} documents to bulk format')
        if error_count > 0:
            print(f'Errors encountered: {error_count}', file=sys.stderr)
        
        if line_count == 0:
            print('Warning: No documents converted!', file=sys.stderr)
            sys.exit(1)
except Exception as e:
    print(f'Fatal error: {e}', file=sys.stderr)
    sys.exit(1)
PYCONVERT
    
    if [ $? -eq 0 ]; then
        print_info Bulk file created successfully: $BULK_FILE
    else
        print_error Failed to create bulk file
        exit 1
    fi
}"
bulk_file = "${BULK_FILE}"
data_file = "${BACKUP_DIR}/elasticsearch/es-data.json"

try:
    with open(data_file, "r") as f, open(bulk_file, "w") as out:
        line_count = 0
        error_count = 0
        
        for line in f:
            line = line.strip()
            if not line:
                continue
            
            try:
                # Parse the JSON line
                doc = json.loads(line)
                
                # Extract _id and _source
                doc_id = doc.get("_id", "")
                source = doc.get("_source", {})
                
                if doc_id and source:
                    # Write action line
                    action = json.dumps({"index": {"_index": index_name, "_id": doc_id}})
                    out.write(action + "\n")
                    
                    # Write source line (as JSON)
                    source_json = json.dumps(source)
                    out.write(source_json + "\n")
                    
                    line_count += 1
                else:
                    error_count += 1
            except json.JSONDecodeError as e:
                error_count += 1
                print(f"Error parsing line: {e}", file=sys.stderr)
                continue
        
        print(f"Converted {line_count} documents to bulk format")
        if error_count > 0:
            print(f"Errors encountered: {error_count}", file=sys.stderr)
except Exception as e:
    print(f"Fatal error: {e}", file=sys.stderr)
    sys.exit(1)
PYCONVERT
    
    if [ $? -eq 0 ]; then
        print_info "Bulk file created successfully: $BULK_FILE"
    else
        print_error "Failed to create bulk file"
        exit 1
    fi
}$//')
        
        if [ -n "$_id" ] && [ -n "$_source" ]; then
            # Write action line
            echo "{\"index\":{\"_index\":\"${INDEX_NAME}\",\"_id\":\"${_id}\"}}" >> "$BULK_FILE"
            # Write source line
            echo "${_source}}" >> "$BULK_FILE"
        fi
    done < "$BACKUP_DIR/elasticsearch/es-data.json"
    
    print_info "Conversion complete. Bulk file: $BULK_FILE"
}

# Restore Elasticsearch index
restore_elasticsearch() {
    print_step "Restoring Elasticsearch index..."
    
    # Check if index already exists
    if docker exec ${ES_CONTAINER} curl -u ${ES_USER}:${ES_PASS} -s "${ES_HOST}/${INDEX_NAME}" > /dev/null 2>&1; then
        print_warn "Index ${INDEX_NAME} already exists. Deleting it..."
        docker exec ${ES_CONTAINER} curl -u ${ES_USER}:${ES_PASS} -X DELETE "${ES_HOST}/${INDEX_NAME}" > /dev/null 2>&1
    fi
    
    # Create index with settings
    print_info "Creating Elasticsearch index with settings..."
    if [ -f "$BACKUP_DIR/elasticsearch/es-analyzer.json" ]; then
        # Check if jq is available, if not use python
        if command -v jq &> /dev/null; then
            # Fix: Double parse JSON string first (file contains escaped JSON)
            # Fix: Double parse JSON string (file contains escaped JSON)
            SETTINGS=$(cat "$BACKUP_DIR/elasticsearch/es-analyzer.json" | jq -r "." | jq -r ".[\"${INDEX_NAME}\"]|.settings")
            SETTINGS=$(python3 << PYINNER
import json
with open("$BACKUP_DIR/elasticsearch/es-analyzer.json", "r") as f:
    content = f.read().strip()
    json_string = json.loads(content)
    data = json.loads(json_string)
    settings = data["${INDEX_NAME}"]["settings"]
    print(json.dumps(settings))
PYINNER
)
            SETTINGS=$(python3 << PYINNER
import json
with open("$BACKUP_DIR/elasticsearch/es-analyzer.json", "r") as f:
    content = f.read().strip()
    json_string = json.loads(content)
    data = json.loads(json_string)
    settings = data["${INDEX_NAME}"]["settings"]
    print(json.dumps(settings))
PYINNER
)
        fi
        docker exec ${ES_CONTAINER} curl -u ${ES_USER}:${ES_PASS} -X PUT "${ES_HOST}/${INDEX_NAME}" \
            -H "Content-Type: application/json" \
            -d "$SETTINGS" > /dev/null 2>&1
    fi
    
    # Apply mapping
    print_info "Applying Elasticsearch mapping..."
    if [ -f "$BACKUP_DIR/elasticsearch/es-mapping.json" ]; then
        if command -v jq &> /dev/null; then
            MAPPING=$(cat "$BACKUP_DIR/elasticsearch/es-mapping.json" | jq -r '.["'${INDEX_NAME}'"].mappings')
        else
            MAPPING=$(python3 -c "import json, sys; data=json.load(sys.stdin); print(json.dumps(data['${INDEX_NAME}']['mappings']))" < "$BACKUP_DIR/elasticsearch/es-mapping.json")
        fi
        docker exec ${ES_CONTAINER} curl -u ${ES_USER}:${ES_PASS} -X PUT "${ES_HOST}/${INDEX_NAME}/_mapping" \
            -H "Content-Type: application/json" \
            -d "$MAPPING" > /dev/null 2>&1
    fi
    
    # Convert and import data
    convert_es_to_bulk
    
    print_info "Importing Elasticsearch data..."
    docker exec -i ${ES_CONTAINER} curl -u ${ES_USER}:${ES_PASS} -X POST "${ES_HOST}/_bulk" \
        -H "Content-Type: application/x-ndjson" \
        --data-binary @- < "$BACKUP_DIR/elasticsearch/es-data-bulk.json" > /dev/null 2>&1
    
    # Refresh index
    docker exec ${ES_CONTAINER} curl -u ${ES_USER}:${ES_PASS} -X POST "${ES_HOST}/${INDEX_NAME}/_refresh" > /dev/null 2>&1
    
    # Verify import
    if command -v jq &> /dev/null; then
        DOC_COUNT=$(docker exec ${ES_CONTAINER} curl -u ${ES_USER}:${ES_PASS} -s "${ES_HOST}/${INDEX_NAME}/_count" | jq -r '.count')
    else
        DOC_COUNT=$(docker exec ${ES_CONTAINER} curl -u ${ES_USER}:${ES_PASS} -s "${ES_HOST}/${INDEX_NAME}/_count" | python3 -c "import json, sys; print(json.load(sys.stdin)['count'])")
    fi
    print_info "Elasticsearch index restored successfully ✓"
    print_info "Document count: ${DOC_COUNT}"
    echo ""
}

# Restore MinIO data (if exists)
restore_minio() {
    print_step "Checking MinIO data..."
    
    if [ -d "$BACKUP_DIR/minio" ] && [ "$(ls -A $BACKUP_DIR/minio 2>/dev/null)" ]; then
        print_info "Restoring MinIO data..."
        
        # Check if MinIO volume exists
        if docker volume inspect ${MINIO_VOLUME} > /dev/null 2>&1; then
            docker run --rm \
                -v ${MINIO_VOLUME}:/data \
                -v "$BACKUP_DIR/minio":/backup \
                alpine sh -c "cp -r /backup/* /data/ 2>/dev/null || true"
            
            print_info "MinIO data restored successfully ✓"
        else
            print_warn "MinIO volume '${MINIO_VOLUME}' not found. Skipping MinIO restore."
            print_warn "You may need to manually copy MinIO data later."
        fi
    else
        print_warn "No MinIO data found in backup. Skipping..."
    fi
    echo ""
}

# Restore configuration files
restore_configs() {
    print_step "Configuration files information..."
    
    if [ -d "$BACKUP_DIR/configs" ]; then
        print_info "Configuration files found in: $BACKUP_DIR/configs"
        print_warn "Please manually copy these files to your RAGFlow configuration directory:"
        ls -1 "$BACKUP_DIR/configs/" | while read file; do
            echo "  - $file"
        done
    else
        print_warn "No configuration files found in backup."
    fi
    echo ""
}

# Main restore function
main() {
    echo ""
    echo "========================================="
    echo "  RAGFlow Backup Restore Script"
    echo "========================================="
    echo ""
    
    check_backup
    check_containers
    
    print_warn "This will restore data from backup dated: $(cat "$BACKUP_DIR/BACKUP_DATE.txt" 2>/dev/null || echo 'Unknown')"
    read -p "Do you want to continue? (yes/no): " confirm
    
    if [ "$confirm" != "yes" ]; then
        print_info "Restore cancelled."
        exit 0
    fi
    
    echo ""
    
    restore_mysql
    restore_elasticsearch
    restore_minio
    restore_configs
    
    echo ""
    print_info "========================================="
    print_info "  Restore completed successfully!"
    print_info "========================================="
    print_warn "Please restart your RAGFlow services:"
    echo "  docker-compose restart"
    echo ""
}

# Run main function
main
