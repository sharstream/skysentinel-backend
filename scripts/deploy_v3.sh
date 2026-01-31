#!/bin/bash
# FastMCP v3 Deployment Script
# Staged rollout with safety checks and rollback capability

set -e

PROJECT_ROOT="/Users/dperezalvarez/Documents/pocs/skysentinel-backend"
cd "$PROJECT_ROOT"

# Colors
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

echo "======================================================================="
echo "FastMCP v3 Deployment - Staged Rollout"
echo "======================================================================="
echo ""

# Function to display usage
show_usage() {
    echo "Usage: $0 [stage]"
    echo ""
    echo "Stages:"
    echo "  prepare    - Backup current setup and install v3"
    echo "  deploy-v2  - Deploy with v2 forced (safe first step)"
    echo "  switch-v3  - Switch to v3 (after monitoring v2)"
    echo "  rollback   - Emergency rollback to v2"
    echo "  validate   - Run validation tests"
    echo "  status     - Check current deployment status"
    echo ""
    echo "Example deployment sequence:"
    echo "  1. ./scripts/deploy_v3.sh prepare"
    echo "  2. ./scripts/deploy_v3.sh deploy-v2"
    echo "  3. [Monitor for 24-48 hours]"
    echo "  4. ./scripts/deploy_v3.sh switch-v3"
    echo "  5. [Monitor for 1 week]"
    echo ""
    exit 1
}

# Function to check current version
check_version() {
    source venv/bin/activate
    python -c "
from src.mcp_server.mcp_adapter import FASTMCP_MAJOR_VERSION, fastmcp_version
print(f'FastMCP Version: {fastmcp_version}')
print(f'Active Adapter: v{FASTMCP_MAJOR_VERSION}')
" 2>/dev/null || echo "Unable to determine version"
    deactivate
}

# Function to validate installation
validate_installation() {
    echo -e "${BLUE}Running validation tests...${NC}"

    if [ ! -f "scripts/validate_phase2.sh" ]; then
        echo -e "${RED}✗ Validation script not found${NC}"
        return 1
    fi

    ./scripts/validate_phase2.sh > /tmp/deploy_validation.log 2>&1

    if [ $? -eq 0 ]; then
        echo -e "${GREEN}✓ All validation tests passed${NC}"
        return 0
    else
        echo -e "${RED}✗ Validation tests failed${NC}"
        echo "Check /tmp/deploy_validation.log for details"
        return 1
    fi
}

# Function to check server health
check_health() {
    local port=${1:-8000}
    local max_attempts=10
    local attempt=0

    echo -e "${BLUE}Checking server health on port ${port}...${NC}"

    while [ $attempt -lt $max_attempts ]; do
        if curl -s "http://localhost:${port}/api/v1/status" > /dev/null 2>&1; then
            echo -e "${GREEN}✓ Server is healthy${NC}"
            return 0
        fi
        attempt=$((attempt + 1))
        sleep 2
    done

    echo -e "${RED}✗ Server health check failed${NC}"
    return 1
}

# Stage: Prepare
stage_prepare() {
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo "Stage 1: Prepare - Backup and Install v3"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo ""

    # Backup current requirements
    if [ ! -f "requirements.v2.backup.txt" ]; then
        echo -e "${BLUE}Backing up current requirements...${NC}"
        cp requirements.txt requirements.v2.backup.txt
        echo -e "${GREEN}✓ Backup created: requirements.v2.backup.txt${NC}"
    else
        echo -e "${YELLOW}⚠ Backup already exists, skipping...${NC}"
    fi

    # Show current version
    echo ""
    echo -e "${BLUE}Current installation:${NC}"
    check_version

    # Install v3
    echo ""
    echo -e "${BLUE}Installing FastMCP v3...${NC}"
    source venv/bin/activate
    pip install 'fastmcp>=3.0.0,<4.0.0' --upgrade

    if [ $? -eq 0 ]; then
        echo -e "${GREEN}✓ FastMCP v3 installed${NC}"
    else
        echo -e "${RED}✗ Installation failed${NC}"
        deactivate
        exit 1
    fi

    deactivate

    # Validate
    echo ""
    if validate_installation; then
        echo ""
        echo -e "${GREEN}✓ Stage 1 Complete: Ready for deployment${NC}"
        echo ""
        echo "Next step:"
        echo "  ./scripts/deploy_v3.sh deploy-v2"
    else
        echo ""
        echo -e "${RED}✗ Validation failed. Check logs and fix issues.${NC}"
        exit 1
    fi
}

# Stage: Deploy with v2 Forced
stage_deploy_v2() {
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo "Stage 2: Deploy with v2 Forced (Safe Mode)"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo ""

    echo -e "${BLUE}Starting server with v2 adapter forced...${NC}"
    echo ""
    echo "Command:"
    echo "  FASTMCP_FORCE_VERSION=2 python app/main.py"
    echo ""
    echo -e "${YELLOW}Note: This deploys v3 but forces v2 behavior${NC}"
    echo -e "${YELLOW}      Monitor for 24-48 hours before switching to v3${NC}"
    echo ""
    echo "To start the server:"
    echo "  FASTMCP_FORCE_VERSION=2 python app/main.py"
    echo ""
    echo "Or with uvicorn:"
    echo "  FASTMCP_FORCE_VERSION=2 uvicorn app.main:app --host 0.0.0.0 --port 8000"
    echo ""
    echo "Monitoring commands:"
    echo "  curl http://localhost:8000/api/v1/status"
    echo "  curl http://localhost:8000/mcp/status"
    echo "  python scripts/check_fastmcp_compatibility.py"
    echo ""
    echo -e "${GREEN}✓ Stage 2 Ready: Start server with v2 forced${NC}"
    echo ""
    echo "After 24-48 hours of monitoring:"
    echo "  ./scripts/deploy_v3.sh switch-v3"
}

# Stage: Switch to v3
stage_switch_v3() {
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo "Stage 3: Switch to v3 (Production Mode)"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo ""

    echo -e "${BLUE}Switching to FastMCP v3 adapter...${NC}"
    echo ""
    echo "Command:"
    echo "  FASTMCP_FORCE_VERSION=3 python app/main.py"
    echo ""
    echo -e "${YELLOW}Note: Now using v3 features (tags, versioning, etc.)${NC}"
    echo -e "${YELLOW}      Monitor for 1 week before removing feature flag${NC}"
    echo ""
    echo "To start the server:"
    echo "  FASTMCP_FORCE_VERSION=3 python app/main.py"
    echo ""
    echo "Or with uvicorn:"
    echo "  FASTMCP_FORCE_VERSION=3 uvicorn app.main:app --host 0.0.0.0 --port 8000"
    echo ""
    echo "New v3 features available:"
    echo "  • Tag-based tool visibility"
    echo "  • Tool versioning"
    echo "  • Direct callable functions"
    echo "  • Advanced observability"
    echo ""
    echo "Monitoring commands:"
    echo "  curl http://localhost:8000/mcp/status"
    echo "  python scripts/check_fastmcp_compatibility.py"
    echo ""
    echo -e "${GREEN}✓ Stage 3 Ready: Start server with v3${NC}"
    echo ""
    echo "After 1 week of stable operation:"
    echo "  Remove FASTMCP_FORCE_VERSION and run normally"
    echo "  python app/main.py  # Uses v3 by default"
}

# Stage: Rollback
stage_rollback() {
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo "Stage: Emergency Rollback to v2"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo ""

    echo -e "${RED}EMERGENCY ROLLBACK INITIATED${NC}"
    echo ""
    echo "Option 1: Quick Rollback (v3 installed, force v2)"
    echo "  FASTMCP_FORCE_VERSION=2 python app/main.py"
    echo ""
    echo "Option 2: Full Rollback (reinstall v2)"
    echo ""

    read -p "Perform full rollback (reinstall v2)? [y/N]: " -n 1 -r
    echo

    if [[ $REPLY =~ ^[Yy]$ ]]; then
        echo -e "${BLUE}Reinstalling FastMCP v2...${NC}"
        source venv/bin/activate
        pip install 'fastmcp>=2.11.0,<3.0.0' --force-reinstall

        if [ $? -eq 0 ]; then
            echo -e "${GREEN}✓ Rolled back to FastMCP v2${NC}"
            check_version

            if validate_installation; then
                echo -e "${GREEN}✓ Rollback successful and validated${NC}"
            else
                echo -e "${YELLOW}⚠ Rollback complete but validation failed${NC}"
            fi
        else
            echo -e "${RED}✗ Rollback failed${NC}"
            deactivate
            exit 1
        fi

        deactivate
    else
        echo "Rollback cancelled. Use Option 1 for quick rollback."
    fi
}

# Stage: Validate
stage_validate() {
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo "Validation Tests"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo ""

    validate_installation
}

# Stage: Status
stage_status() {
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo "Current Deployment Status"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo ""

    echo -e "${BLUE}Installation:${NC}"
    check_version

    echo ""
    echo -e "${BLUE}Backup status:${NC}"
    if [ -f "requirements.v2.backup.txt" ]; then
        echo -e "${GREEN}✓ v2 backup exists${NC}"
    else
        echo -e "${YELLOW}⚠ No v2 backup found${NC}"
    fi

    echo ""
    echo -e "${BLUE}Environment variable:${NC}"
    if [ -n "$FASTMCP_FORCE_VERSION" ]; then
        echo "FASTMCP_FORCE_VERSION=$FASTMCP_FORCE_VERSION"
    else
        echo "Not set (using detected version)"
    fi

    echo ""
    echo -e "${BLUE}Server health:${NC}"
    if curl -s "http://localhost:8000/api/v1/status" > /dev/null 2>&1; then
        echo -e "${GREEN}✓ Server is running${NC}"
        echo ""
        curl -s "http://localhost:8000/mcp/status" | python -m json.tool 2>/dev/null || echo "Unable to parse MCP status"
    else
        echo -e "${YELLOW}⚠ Server is not running or not responding${NC}"
    fi
}

# Main script logic
case "${1:-}" in
    prepare)
        stage_prepare
        ;;
    deploy-v2)
        stage_deploy_v2
        ;;
    switch-v3)
        stage_switch_v3
        ;;
    rollback)
        stage_rollback
        ;;
    validate)
        stage_validate
        ;;
    status)
        stage_status
        ;;
    *)
        show_usage
        ;;
esac
