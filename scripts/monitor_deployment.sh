#!/bin/bash
# FastMCP v3 Deployment Monitoring Script
# Real-time monitoring of server health and performance

PROJECT_ROOT="/Users/dperezalvarez/Documents/pocs/skysentinel-backend"
cd "$PROJECT_ROOT"

# Colors
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

# Default values
INTERVAL=30
DURATION=3600
HOST="localhost"
PORT=8000

# Parse arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        -i|--interval)
            INTERVAL="$2"
            shift 2
            ;;
        -d|--duration)
            DURATION="$2"
            shift 2
            ;;
        -h|--host)
            HOST="$2"
            shift 2
            ;;
        -p|--port)
            PORT="$2"
            shift 2
            ;;
        --help)
            echo "Usage: $0 [options]"
            echo ""
            echo "Options:"
            echo "  -i, --interval SECONDS    Check interval (default: 30)"
            echo "  -d, --duration SECONDS    Total monitoring duration (default: 3600)"
            echo "  -h, --host HOST          Server host (default: localhost)"
            echo "  -p, --port PORT          Server port (default: 8000)"
            echo ""
            echo "Example:"
            echo "  $0 -i 60 -d 7200    # Monitor every 60s for 2 hours"
            exit 0
            ;;
        *)
            echo "Unknown option: $1"
            exit 1
            ;;
    esac
done

echo "======================================================================="
echo "FastMCP Deployment Monitoring"
echo "======================================================================="
echo ""
echo "Configuration:"
echo "  Host:     $HOST:$PORT"
echo "  Interval: ${INTERVAL}s"
echo "  Duration: ${DURATION}s ($(($DURATION / 60)) minutes)"
echo ""
echo "Press Ctrl+C to stop"
echo ""

START_TIME=$(date +%s)
CHECK_COUNT=0
SUCCESS_COUNT=0
FAILURE_COUNT=0

# Log file
LOG_FILE="/tmp/fastmcp_monitor_$(date +%Y%m%d_%H%M%S).log"
echo "Logging to: $LOG_FILE"
echo ""

while true; do
    CURRENT_TIME=$(date +%s)
    ELAPSED=$((CURRENT_TIME - START_TIME))

    if [ $ELAPSED -ge $DURATION ]; then
        echo ""
        echo "Monitoring duration complete"
        break
    fi

    CHECK_COUNT=$((CHECK_COUNT + 1))
    TIMESTAMP=$(date '+%Y-%m-%d %H:%M:%S')

    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo "Check #$CHECK_COUNT - $TIMESTAMP"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

    # Test 1: API Status Endpoint
    echo -n "API Status: "
    if API_RESPONSE=$(curl -s -w "\n%{http_code}" "http://${HOST}:${PORT}/api/v1/status" 2>/dev/null); then
        HTTP_CODE=$(echo "$API_RESPONSE" | tail -1)
        BODY=$(echo "$API_RESPONSE" | head -n -1)

        if [ "$HTTP_CODE" = "200" ]; then
            echo -e "${GREEN}✓ OK (HTTP $HTTP_CODE)${NC}"
            SUCCESS_COUNT=$((SUCCESS_COUNT + 1))

            # Extract status
            STATUS=$(echo "$BODY" | python -c "import json, sys; print(json.load(sys.stdin).get('status', 'unknown'))" 2>/dev/null || echo "unknown")
            echo "  Status: $STATUS"
        else
            echo -e "${RED}✗ FAIL (HTTP $HTTP_CODE)${NC}"
            FAILURE_COUNT=$((FAILURE_COUNT + 1))
        fi
    else
        echo -e "${RED}✗ UNREACHABLE${NC}"
        FAILURE_COUNT=$((FAILURE_COUNT + 1))
    fi

    # Test 2: MCP Status Endpoint
    echo -n "MCP Status: "
    if MCP_RESPONSE=$(curl -s -w "\n%{http_code}" "http://${HOST}:${PORT}/mcp/status" 2>/dev/null); then
        HTTP_CODE=$(echo "$MCP_RESPONSE" | tail -1)
        BODY=$(echo "$MCP_RESPONSE" | head -n -1)

        if [ "$HTTP_CODE" = "200" ]; then
            echo -e "${GREEN}✓ OK (HTTP $HTTP_CODE)${NC}"

            # Extract MCP info
            TOOLS=$(echo "$BODY" | python -c "import json, sys; print(json.load(sys.stdin).get('tools_registered', 'unknown'))" 2>/dev/null || echo "unknown")
            SERVER_NAME=$(echo "$BODY" | python -c "import json, sys; print(json.load(sys.stdin).get('server_name', 'unknown'))" 2>/dev/null || echo "unknown")
            echo "  Server: $SERVER_NAME"
            echo "  Tools: $TOOLS"
        else
            echo -e "${RED}✗ FAIL (HTTP $HTTP_CODE)${NC}"
        fi
    else
        echo -e "${RED}✗ UNREACHABLE${NC}"
    fi

    # Test 3: Tool Catalog
    echo -n "Tool List: "
    if TOOLS_RESPONSE=$(curl -s -w "\n%{http_code}" "http://${HOST}:${PORT}/mcp/tools/list" 2>/dev/null); then
        HTTP_CODE=$(echo "$TOOLS_RESPONSE" | tail -1)
        BODY=$(echo "$TOOLS_RESPONSE" | head -n -1)

        if [ "$HTTP_CODE" = "200" ]; then
            TOOL_COUNT=$(echo "$BODY" | python -c "import json, sys; print(len(json.load(sys.stdin).get('tools', [])))" 2>/dev/null || echo "0")
            echo -e "${GREEN}✓ OK (${TOOL_COUNT} tools)${NC}"
        else
            echo -e "${RED}✗ FAIL (HTTP $HTTP_CODE)${NC}"
        fi
    else
        echo -e "${RED}✗ UNREACHABLE${NC}"
    fi

    # Test 4: Adapter Version
    echo -n "Adapter: "
    if [ -f "venv/bin/activate" ]; then
        source venv/bin/activate
        ADAPTER_VERSION=$(python -c "
import os
os.chdir('$PROJECT_ROOT')
from src.mcp_server.mcp_adapter import FASTMCP_MAJOR_VERSION
print(f'v{FASTMCP_MAJOR_VERSION}')
" 2>/dev/null || echo "unknown")
        echo "$ADAPTER_VERSION"
        deactivate
    else
        echo "unknown"
    fi

    # Statistics
    echo ""
    echo "Statistics:"
    SUCCESS_RATE=$((SUCCESS_COUNT * 100 / CHECK_COUNT))
    echo "  Total Checks: $CHECK_COUNT"
    echo "  Successful: $SUCCESS_COUNT ($SUCCESS_RATE%)"
    echo "  Failed: $FAILURE_COUNT"
    echo "  Elapsed: ${ELAPSED}s / ${DURATION}s"

    # Log to file
    echo "$TIMESTAMP,CHECK_$CHECK_COUNT,SUCCESS=$SUCCESS_COUNT,FAIL=$FAILURE_COUNT" >> "$LOG_FILE"

    # Alert if failure rate is high
    if [ $CHECK_COUNT -ge 3 ] && [ $SUCCESS_RATE -lt 80 ]; then
        echo ""
        echo -e "${RED}⚠ WARNING: Success rate below 80%${NC}"
        echo -e "${YELLOW}Consider investigating or rolling back${NC}"
    fi

    echo ""

    # Wait for next check
    if [ $ELAPSED -lt $DURATION ]; then
        sleep $INTERVAL
    fi
done

# Final summary
echo "======================================================================="
echo "Monitoring Complete"
echo "======================================================================="
echo ""
echo "Final Statistics:"
echo "  Total Checks: $CHECK_COUNT"
echo "  Successful: $SUCCESS_COUNT ($(($SUCCESS_COUNT * 100 / $CHECK_COUNT))%)"
echo "  Failed: $FAILURE_COUNT"
echo "  Duration: ${ELAPSED}s"
echo ""
echo "Log saved to: $LOG_FILE"
echo ""

if [ $FAILURE_COUNT -eq 0 ]; then
    echo -e "${GREEN}✓ All checks passed - Deployment stable${NC}"
    exit 0
elif [ $((SUCCESS_COUNT * 100 / CHECK_COUNT)) -ge 95 ]; then
    echo -e "${YELLOW}⚠ Minor issues detected but mostly stable${NC}"
    exit 0
else
    echo -e "${RED}✗ Significant issues detected - Review logs${NC}"
    exit 1
fi
