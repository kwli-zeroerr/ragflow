#!/bin/bash
# Fix for Elasticsearch restore issue
BACKUP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INDEX_NAME="ragflow_1a54d3c4244e48c7991c7e0f796ca543"

# Fix analyzer JSON - it's a JSON string, needs to be parsed twice
if [ -f "$BACKUP_DIR/elasticsearch/es-analyzer.json" ]; then
    # Parse the JSON string to get the actual JSON object
    python3 << PYEOF
import json
with open("$BACKUP_DIR/elasticsearch/es-analyzer.json", 'r') as f:
    content = f.read().strip()
    # Parse the JSON string
    data = json.loads(content)
    # Extract settings
    settings = data["$INDEX_NAME"]["settings"]
    print(json.dumps(settings))
PYEOF
fi
