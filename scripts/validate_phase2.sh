#!/bin/bash
# Phase 2 Validation Script
# Validates that all enhancements are non-breaking and work in both v2 and v3

set -e

PROJECT_ROOT="/Users/dperezalvarez/Documents/pocs/skysentinel-backend"
cd "$PROJECT_ROOT"

echo "======================================================================="
echo "Phase 2 Validation: Enhanced Tools with Tags & Metadata"
echo "======================================================================="
echo ""

# Colors for output
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Test counter
TESTS_PASSED=0
TESTS_FAILED=0

run_test() {
    local test_name="$1"
    local test_command="$2"

    echo -e "${BLUE}Testing:${NC} $test_name"
    if eval "$test_command" > /dev/null 2>&1; then
        echo -e "${GREEN}✓ PASS${NC}: $test_name"
        ((TESTS_PASSED++))
    else
        echo -e "${YELLOW}✗ FAIL${NC}: $test_name"
        ((TESTS_FAILED++))
    fi
    echo ""
}

echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "1. Backward Compatibility Tests (v2)"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""

source venv/bin/activate

# Test 1: v2 adapter loads
run_test "v2 Adapter Initialization" "python -c 'from src.mcp_server.mcp_adapter import get_mcp_adapter; get_mcp_adapter()'"

# Test 2: All tools register
run_test "v2 Tool Registration" "python -c '
from src.mcp_server import server
adapter = server.get_adapter()
tools = adapter.list_tools()
assert len(tools) == 4, f\"Expected 4 tools, got {len(tools)}\"
'"

# Test 3: Metadata preserved
run_test "v2 Metadata Preservation" "python -c '
from src.mcp_server import server
adapter = server.get_adapter()
tool = adapter.get_tool_definition(\"analyze_fuel_consumption\")
assert \"tags\" in tool, \"Tags not preserved\"
assert \"version\" in tool, \"Version not preserved\"
assert tool[\"version\"] == \"1.0.0\", \"Wrong version\"
'"

# Test 4: Tools remain callable
run_test "v2 Tool Execution" "python -c '
from src.mcp_server import server
adapter = server.get_adapter()
tool = adapter.get_tool_definition(\"analyze_fuel_consumption\")
func = tool[\"function\"]
import asyncio
result = asyncio.run(func(\"TEST123\", 5000, 10000, 100, 200, 35000, 450))
assert \"flight_id\" in result, \"Tool execution failed\"
'"

# Test 5: Tool descriptions updated
run_test "v2 Enhanced Descriptions" "python -c '
from src.mcp_server import server
adapter = server.get_adapter()
tools = adapter.list_tools()
fuel_tool = next(t for t in tools if t[\"name\"] == \"analyze_fuel_consumption\")
assert len(fuel_tool[\"description\"]) > 20, \"Description too short\"
'"

echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "2. Forward Compatibility Tests (v3)"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""

deactivate
source venv_v3_test/bin/activate

# Test 6: v3 adapter loads
run_test "v3 Adapter Initialization" "python -c 'from src.mcp_server.mcp_adapter import get_mcp_adapter; get_mcp_adapter()'"

# Test 7: All tools register with tags
run_test "v3 Tool Registration with Tags" "python -c '
from src.mcp_server import server
adapter = server.get_adapter()
tool = adapter.get_tool_definition(\"analyze_fuel_consumption\")
assert len(tool[\"tags\"]) > 0, \"No tags found\"
assert \"aerospace\" in tool[\"tags\"], \"Missing aerospace tag\"
assert \"safety-critical\" in tool[\"tags\"], \"Missing safety-critical tag\"
'"

# Test 8: Version metadata
run_test "v3 Version Metadata" "python -c '
from src.mcp_server import server
adapter = server.get_adapter()
for tool_name in [\"analyze_fuel_consumption\", \"detect_pressure_anomaly\", \"predict_trajectory\", \"get_aircraft_status\"]:
    tool = adapter.get_tool_definition(tool_name)
    assert tool[\"version\"] == \"1.0.0\", f\"{tool_name}: Wrong version\"
'"

# Test 9: Decorated functions callable
run_test "v3 Direct Callable Functions" "python -c '
from src.mcp_server import server
adapter = server.get_adapter()
tool = adapter.get_tool_definition(\"analyze_fuel_consumption\")
func = tool[\"decorated_function\"]
import asyncio
result = asyncio.run(func(\"TEST456\", 5000, 10000, 100, 200, 35000, 450))
assert result[\"flight_id\"] == \"TEST456\", \"Direct call failed\"
'"

# Test 10: Visibility control methods
run_test "v3 Visibility Control" "python -c '
from src.mcp_server import server
adapter = server.get_adapter()
adapter.enable_tools([\"analyze_fuel_consumption\"])
adapter.disable_tools([\"predict_trajectory\"])
adapter.enable_by_tags({\"safety-critical\"}, only=True)
adapter.disable_by_tags({\"diagnostics\"})
print(\"Visibility control methods work\")
'"

echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "3. Feature Flag Tests"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""

# Test 11: Force v2 with v3 installed
run_test "Feature Flag: Force v2" "FASTMCP_FORCE_VERSION=2 python -c '
from src.mcp_server.mcp_adapter import get_mcp_adapter, FASTMCP_MAJOR_VERSION
assert FASTMCP_MAJOR_VERSION == 2, \"Version forcing failed\"
adapter = get_mcp_adapter()
assert adapter.__class__.__name__ == \"FastMCPv2Adapter\", \"Wrong adapter\"
'"

# Test 12: Force v3 explicitly
run_test "Feature Flag: Force v3" "FASTMCP_FORCE_VERSION=3 python -c '
from src.mcp_server.mcp_adapter import get_mcp_adapter, FASTMCP_MAJOR_VERSION
assert FASTMCP_MAJOR_VERSION == 3, \"Version forcing failed\"
adapter = get_mcp_adapter()
assert adapter.__class__.__name__ == \"FastMCPv3Adapter\", \"Wrong adapter\"
'"

echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "4. Integration Tests"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""

deactivate
source venv/bin/activate

# Test 13: MCP endpoints work
run_test "MCP Endpoints Import" "python -c '
from src.api.mcp_endpoints import router
assert router.prefix == \"/mcp\", \"Wrong router prefix\"
'"

# Test 14: Tool injector works with tags
run_test "Tool Injector with Tags" "python -c '
from src.mcp_server.tool_injector import DynamicToolInjector
from src.mcp_server.server import get_adapter
from src.skills.registry import SkillRegistry
adapter = get_adapter()
skills = SkillRegistry()
injector = DynamicToolInjector(adapter, skills)
catalog = injector.get_all_available()
assert len(catalog[\"tools\"]) == 4, \"Wrong tool count\"
'"

# Test 15: All 4 aerospace tools present
run_test "All Aerospace Tools Present" "python -c '
from src.mcp_server import server
adapter = server.get_adapter()
tools = adapter.list_tools()
tool_names = {t[\"name\"] for t in tools}
expected = {\"analyze_fuel_consumption\", \"detect_pressure_anomaly\", \"predict_trajectory\", \"get_aircraft_status\"}
assert tool_names == expected, f\"Missing tools: {expected - tool_names}\"
'"

deactivate

echo ""
echo "======================================================================="
echo "Validation Results"
echo "======================================================================="
echo ""
echo -e "${GREEN}Tests Passed: $TESTS_PASSED${NC}"
if [ $TESTS_FAILED -gt 0 ]; then
    echo -e "${YELLOW}Tests Failed: $TESTS_FAILED${NC}"
    exit 1
else
    echo -e "${GREEN}Tests Failed: 0${NC}"
fi
echo ""
echo "✓ Phase 2 validation complete!"
echo "✓ All enhancements are non-breaking"
echo "✓ Both v2 and v3 fully functional"
echo "✓ Ready for Phase 3 (Testing) or Phase 4 (Deployment)"
echo ""
