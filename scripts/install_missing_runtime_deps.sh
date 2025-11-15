#!/usr/bin/env bash
set -euo pipefail

# This script repeatedly calls the RAG API health endpoint and installs missing
# Python modules reported like: {"status":"degraded","error":"No module named 'xxx'"}
# It tries to resolve common name mismatches (roman_numbers -> roman-numbers, ruamel -> ruamel.yaml).

RAG_API_URL="${RAG_API_URL:-http://127.0.0.1:9999/rag/health}"
PIP_BIN="${PIP_BIN:-python -m pip}"
MAX_ROUNDS="${MAX_ROUNDS:-50}"

echo "Using health endpoint: ${RAG_API_URL}"
echo "Using pip: ${PIP_BIN}"

round=0
while (( round < MAX_ROUNDS )); do
  round=$((round+1))
  echo "[Round ${round}] Checking health..."

  # Fetch health JSON (tolerate non-200)
  resp=$(curl -sS -m 5 "${RAG_API_URL}" || true)
  echo "Response: ${resp}"

  # If empty, wait and retry
  if [[ -z "${resp}" ]]; then
    sleep 1
    continue
  fi

  # If looks OK
  if echo "${resp}" | grep -q '"status"\s*:\s*"ok"'; then
    echo "Service healthy. Done."
    exit 0
  fi

  # If degraded due to missing module like: No module named 'xxx'
  if echo "${resp}" | grep -q "No module named '"; then
    mod=$(echo "${resp}" | sed -n "s/.*No module named '\([^']\+\)'.*/\1/p")
    if [[ -z "${mod}" ]]; then
      echo "Could not parse missing module name."
      sleep 1
      continue
    fi

    pkg="${mod}"
    # Map some known mismatches between import name and pip package name
    case "${mod}" in
      roman_numbers) pkg="roman-numbers==1.0.2" ;;
      ruamel|ruamel.yaml) pkg="ruamel.yaml>=0.18.6,<0.19.0" ;;
      PIL) pkg="pillow" ;;
      cv2) pkg="opencv-python==4.10.0.84" ;;
      opencv_python_headless|opencv-python-headless) pkg="opencv-python-headless==4.10.0.84" ;;
      PyICU|icu|ICU|pyicu) pkg="pyicu>=2.15.3,<3.0.0" ;;
      tiktoken) pkg="tiktoken==0.7.0" ;;
      filelock) pkg="filelock==3.15.4" ;;
      pdfplumber) pkg="pdfplumber==0.10.4" ;;
      cn2an) pkg="cn2an==0.5.22" ;;
    esac

    echo "Installing missing dependency: ${pkg}"
    set +e
    ${PIP_BIN} install -q ${pkg}
    rc=$?
    set -e
    if (( rc != 0 )); then
      echo "Install failed for: ${pkg} (rc=${rc}). Continuing..."
    fi
    sleep 1
    continue
  fi

  # If degraded for other reasons, show and stop to avoid endless loop
  if echo "${resp}" | grep -q '"status"\s*:\s*"degraded"'; then
    echo "Service degraded for non-import reason. Stop here."
    exit 2
  fi

  sleep 1
done

echo "Reached MAX_ROUNDS=${MAX_ROUNDS} without healthy status."
exit 3



