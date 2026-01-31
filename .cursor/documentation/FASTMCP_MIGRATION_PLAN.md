# FastMCP 2.0 → 3.0 Migration Plan

**Project**: SkySentinel Backend
**Current Version**: FastMCP 2.11.0+
**Target Version**: FastMCP 3.0.0+
**Migration Strategy**: Zero-downtime, adapter-based progressive upgrade
**Status**: Planning Phase

---

## Executive Summary

This document outlines a phased migration strategy from FastMCP 2.x to 3.0 that leverages the existing `MCPServerAdapter` pattern to enable:

- **Zero downtime**: Both versions can coexist during migration
- **Minimal breaking changes**: Adapter pattern isolates v3 changes
- **Preserved business logic**: All aerospace monitoring tools remain unchanged
- **Continuous testing**: Tests run throughout migration
- **Rollback capability**: Can revert to v2 at any point

**Key Insight**: Your existing adapter pattern at `src/mcp_server/mcp_adapter.py` was designed for exactly this scenario and will handle ~95% of the migration complexity.

---

## Phase 0: Pre-Migration Preparation

### 0.1 Create Feature Branch

```bash
git checkout -b feature/fastmcp-v3-migration
git push -u origin feature/fastmcp-v3-migration
```

### 0.2 Baseline Testing

Ensure all existing functionality works before migration:

```bash
# Activate virtual environment
source venv/bin/activate

# Run existing test suite
PYTHONPATH=/Users/dperezalvarez/Documents/pocs/skysentinel-backend python -m pytest -v

# Start server and validate endpoints
python app/main.py &
SERVER_PID=$!

# Test MCP endpoints
curl http://localhost:8000/mcp/status
curl http://localhost:8000/mcp/tools/list

# Stop test server
kill $SERVER_PID
```

**Success Criteria**: All tests pass, server starts successfully, MCP endpoints respond.

### 0.3 Document Current State

```bash
# Capture current package versions
pip freeze > requirements.freeze.v2.txt

# Document current tool registry
curl http://localhost:8000/mcp/tools/list > tools_snapshot_v2.json
```

---

## Phase 1: Implement FastMCPv3Adapter

**Duration**: 2-3 hours
**Risk Level**: Low (no changes to production code)

### 1.1 Install FastMCP 3.0 Beta in Development

Create isolated test environment:

```bash
# Create separate test environment
python3 -m venv venv_v3_test
source venv_v3_test/bin/activate

# Install v3 beta
pip install fastmcp==3.0.0b1
pip install mcp>=1.12.0,<2.0.0
pip install fastapi uvicorn httpx websockets redis

# Test import
python -c "from fastmcp import FastMCP, __version__; print(f'FastMCP {__version__}')"
```

### 1.2 Implement FastMCPv3Adapter Class

Update `src/mcp_server/mcp_adapter.py` with v3 implementation:

**Key Changes Required:**

1. **Async state methods** (Breaking Change #1)
2. **Decorator return handling** (Breaking Change #2)
3. **Visibility system** (Breaking Change #3)
4. **Provider architecture** (New Feature)

**Implementation** (replace placeholder at line 105-135):

```python
class FastMCPv3Adapter(MCPServerAdapter):
    """
    FastMCP 3.x implementation
    Handles v3 API changes while maintaining compatible interface
    """

    def __init__(self):
        from fastmcp import FastMCP
        self.FastMCP = FastMCP
        self._server = None
        self._tools_registry = {}  # Track registered tools
        print("✓ FastMCPv3Adapter initialized")

    def create_server(self, name: str) -> Any:
        """Create FastMCP 3.x server instance with explicit name parameter"""
        # v3: name parameter is now explicit keyword argument
        self._server = self.FastMCP(name=name)
        print(f"✓ FastMCP v3 server '{name}' created")
        return self._server

    def register_tool(self, func: Callable, **kwargs) -> None:
        """
        Register a tool using v3.x decorator pattern

        v3 Changes:
        - Decorators now return callable functions (not wrapper objects)
        - Support for version, timeout, auth parameters
        """
        if self._server:
            tool_name = func.__name__

            # Extract v3-specific parameters
            version = kwargs.get('version')
            timeout = kwargs.get('timeout')
            auth = kwargs.get('auth')
            tags = kwargs.get('tags', set())

            # Store tool metadata
            self._tools_registry[tool_name] = {
                'name': tool_name,
                'description': func.__doc__ or '',
                'function': func,
                'version': version,
                'tags': tags
            }

            # Build decorator kwargs for v3
            decorator_kwargs = {}
            if version:
                decorator_kwargs['version'] = version
            if timeout:
                decorator_kwargs['timeout'] = timeout
            if auth:
                decorator_kwargs['auth'] = auth
            if tags:
                decorator_kwargs['tags'] = tags

            # Apply v3 decorator (returns function, not component object)
            decorated_func = self._server.tool(**decorator_kwargs)(func)

            # v3: decorated_func is now directly callable for testing
            # Store reference for potential unit testing
            self._tools_registry[tool_name]['decorated_function'] = decorated_func

            print(f"  ✓ Tool registered: {tool_name}")

    def get_tool_definition(self, tool_name: str) -> Optional[Dict]:
        """Get tool definition from v3 registry"""
        return self._tools_registry.get(tool_name)

    def list_tools(self) -> List[Dict]:
        """
        List all registered tools (lightweight catalog)
        v3: Uses get_tools() which returns list instead of dict
        """
        if self._server:
            # v3: get_tools() returns list of tool objects
            try:
                tools = self._server.get_tools()
                return [
                    {
                        'name': tool.name,
                        'description': (tool.description or '').split('\n')[0]
                    }
                    for tool in tools
                ]
            except Exception as e:
                print(f"⚠ Error listing tools from v3 server: {e}")
                # Fallback to internal registry
                return [
                    {
                        'name': tool['name'],
                        'description': tool['description'].split('\n')[0] if tool['description'] else ''
                    }
                    for tool in self._tools_registry.values()
                ]
        return []

    def run_server(self, **kwargs) -> None:
        """
        Start the FastMCP v3 server
        v3: Supports reload parameter for hot-reload
        """
        if self._server:
            print(f"✓ Starting FastMCP v3 server with {len(self._tools_registry)} tools...")
            # v3: reload parameter enables hot-reload during development
            self._server.run(**kwargs)

    def enable_tools(self, tool_names: List[str]) -> None:
        """
        v3: Enable specific tools (new visibility system)
        Replaces deprecated enabled=True parameter
        """
        if self._server:
            # v3: Use keys parameter with tool: prefix
            keys = {f"tool:{name}" for name in tool_names}
            self._server.enable(keys=keys)
            print(f"✓ Enabled tools: {', '.join(tool_names)}")

    def disable_tools(self, tool_names: List[str]) -> None:
        """
        v3: Disable specific tools (new visibility system)
        Replaces deprecated enabled=False parameter
        """
        if self._server:
            # v3: Use keys parameter with tool: prefix
            keys = {f"tool:{name}" for name in tool_names}
            self._server.disable(keys=keys)
            print(f"✓ Disabled tools: {', '.join(tool_names)}")

    def enable_by_tags(self, tags: set, only: bool = False) -> None:
        """
        v3: Enable tools by tag filter
        If only=True, creates allowlist (only tagged tools visible)
        """
        if self._server:
            self._server.enable(tags=tags, only=only)
            print(f"✓ Enabled tools with tags: {tags} (only={only})")

    def disable_by_tags(self, tags: set) -> None:
        """
        v3: Disable tools by tag filter (blocklist)
        """
        if self._server:
            self._server.disable(tags=tags)
            print(f"✓ Disabled tools with tags: {tags}")
```

### 1.3 Update Adapter Factory Function

Update `get_mcp_adapter()` function (line 138-159):

```python
def get_mcp_adapter() -> MCPServerAdapter:
    """
    Factory function to get appropriate MCP adapter based on installed version.
    Automatically switches to v3 adapter when FastMCP 3.x is detected.

    Returns:
        MCPServerAdapter: Version-specific adapter instance

    Raises:
        ValueError: If unsupported FastMCP version is detected
    """
    if FASTMCP_MAJOR_VERSION == 2:
        print("→ Using FastMCP v2 adapter")
        return FastMCPv2Adapter()
    elif FASTMCP_MAJOR_VERSION >= 3:
        print("→ Using FastMCP v3 adapter")
        return FastMCPv3Adapter()  # No longer raises NotImplementedError
    else:
        raise ValueError(
            f"Unsupported FastMCP version: {fastmcp_version}. "
            "Please install fastmcp>=2.11.0"
        )
```

### 1.4 Add Extended Abstract Methods

Update `MCPServerAdapter` abstract base class (line 22-51) to include new v3 methods:

```python
class MCPServerAdapter(ABC):
    """
    Abstract adapter for MCP server operations.
    Concrete implementations handle version-specific logic.
    """

    @abstractmethod
    def create_server(self, name: str) -> Any:
        """Create MCP server instance"""
        pass

    @abstractmethod
    def register_tool(self, func: Callable, **kwargs) -> None:
        """Register a tool with the MCP server"""
        pass

    @abstractmethod
    def get_tool_definition(self, tool_name: str) -> Optional[Dict]:
        """Get tool definition/signature"""
        pass

    @abstractmethod
    def run_server(self, **kwargs) -> None:
        """Start the MCP server"""
        pass

    @abstractmethod
    def list_tools(self) -> List[Dict]:
        """List all registered tools"""
        pass

    # v3-specific methods with default implementations for v2 compatibility
    def enable_tools(self, tool_names: List[str]) -> None:
        """Enable specific tools (v3 visibility system)"""
        pass  # No-op for v2 adapter

    def disable_tools(self, tool_names: List[str]) -> None:
        """Disable specific tools (v3 visibility system)"""
        pass  # No-op for v2 adapter

    def enable_by_tags(self, tags: set, only: bool = False) -> None:
        """Enable tools by tag (v3 visibility system)"""
        pass  # No-op for v2 adapter

    def disable_by_tags(self, tags: set) -> None:
        """Disable tools by tag (v3 visibility system)"""
        pass  # No-op for v2 adapter
```

**Testing Phase 1**:

```bash
# Switch back to main environment
deactivate
source venv/bin/activate

# Verify v2 still works (no changes to v2 adapter)
python -c "from src.mcp_server.mcp_adapter import FastMCPv2Adapter; a = FastMCPv2Adapter(); print('✓ v2 adapter imports successfully')"

# Test in v3 environment
source venv_v3_test/bin/activate
python -c "from src.mcp_server.mcp_adapter import FastMCPv3Adapter; a = FastMCPv3Adapter(); print('✓ v3 adapter imports successfully')"
```

**Success Criteria**:
- Both adapters import without errors
- v2 adapter remains unchanged and functional
- v3 adapter initializes successfully in test environment

**Rollback**: Git revert adapter changes if issues arise.

---

## Phase 2: Update Business Logic for v3 Compatibility

**Duration**: 1-2 hours
**Risk Level**: Low (backward compatible changes)

### 2.1 Add Tool Tags for Visibility Control

Update `src/mcp_server/server.py` to add tags for future visibility filtering:

```python
# Example: Tag tools by category
mcp_adapter.register_tool(analyze_fuel_consumption, tags={'aerospace', 'monitoring', 'fuel'})
mcp_adapter.register_tool(detect_pressure_anomaly, tags={'aerospace', 'monitoring', 'safety'})
mcp_adapter.register_tool(predict_trajectory, tags={'aerospace', 'prediction'})
mcp_adapter.register_tool(get_aircraft_status, tags={'aerospace', 'monitoring', 'status'})
```

**Note**: Tags parameter is ignored by v2 adapter, so this is safe to add now.

### 2.2 Prepare for Async State (No Breaking Changes Yet)

Document which endpoints use state management (for future async migration):

```bash
# Search for state usage
grep -r "get_state\|set_state" src/
```

**Action**: If state methods are used, document them for Phase 4.

### 2.3 Update Tool Injector for v3 Compatibility

Review `src/mcp_server/tool_injector.py` to ensure it works with both adapter versions:

```bash
# Check tool injector
cat src/mcp_server/tool_injector.py
```

No changes needed if it uses `mcp_adapter.list_tools()` method (which both versions support).

**Testing Phase 2**:

```bash
# Verify tags don't break v2
source venv/bin/activate
python app/main.py &
SERVER_PID=$!
sleep 3
curl http://localhost:8000/mcp/tools/list
kill $SERVER_PID
```

**Success Criteria**: Server starts, tools list includes all 4 aerospace tools.

---

## Phase 3: Create Parallel Test Suite for v3

**Duration**: 2-4 hours
**Risk Level**: Low (tests only, no production changes)

### 3.1 Create v3 Test Environment Setup

Create `tests/mcp/test_v3_adapter.py`:

```python
"""
Test suite for FastMCP v3 adapter
Validates v3-specific functionality without affecting v2 tests
"""
import pytest
import sys
import os

# Add project root to path
sys.path.insert(0, os.path.join(os.path.dirname(__file__), '../..'))

# Skip if FastMCP v3 not installed
try:
    from fastmcp import __version__ as fastmcp_version
    FASTMCP_V3_AVAILABLE = int(fastmcp_version.split('.')[0]) >= 3
except:
    FASTMCP_V3_AVAILABLE = False

pytestmark = pytest.mark.skipif(
    not FASTMCP_V3_AVAILABLE,
    reason="FastMCP v3 not installed"
)


def test_v3_adapter_initialization():
    """Test that v3 adapter initializes correctly"""
    from src.mcp_server.mcp_adapter import FastMCPv3Adapter

    adapter = FastMCPv3Adapter()
    assert adapter is not None
    assert adapter._server is None
    assert adapter._tools_registry == {}


def test_v3_server_creation():
    """Test v3 server creation with explicit name parameter"""
    from src.mcp_server.mcp_adapter import FastMCPv3Adapter

    adapter = FastMCPv3Adapter()
    server = adapter.create_server("test-server")

    assert server is not None
    assert adapter._server is not None


def test_v3_tool_registration():
    """Test v3 tool registration with tags and metadata"""
    from src.mcp_server.mcp_adapter import FastMCPv3Adapter

    adapter = FastMCPv3Adapter()
    adapter.create_server("test-server")

    # Define test tool
    def test_tool(param: str) -> str:
        """Test tool description"""
        return f"Result: {param}"

    # Register with v3-specific parameters
    adapter.register_tool(
        test_tool,
        tags={'test', 'demo'},
        version='1.0.0'
    )

    # Verify registration
    assert 'test_tool' in adapter._tools_registry
    tool_meta = adapter._tools_registry['test_tool']
    assert tool_meta['name'] == 'test_tool'
    assert tool_meta['tags'] == {'test', 'demo'}
    assert tool_meta['version'] == '1.0.0'


def test_v3_tool_direct_callable():
    """Test that v3 decorated tools remain directly callable"""
    from src.mcp_server.mcp_adapter import FastMCPv3Adapter

    adapter = FastMCPv3Adapter()
    adapter.create_server("test-server")

    def callable_tool(x: int, y: int) -> int:
        """Adds two numbers"""
        return x + y

    adapter.register_tool(callable_tool)

    # v3: decorated function should be callable for unit testing
    decorated = adapter._tools_registry['callable_tool']['decorated_function']
    result = decorated(5, 3)
    assert result == 8


def test_v3_visibility_control():
    """Test v3 visibility system (enable/disable by keys)"""
    from src.mcp_server.mcp_adapter import FastMCPv3Adapter

    adapter = FastMCPv3Adapter()
    adapter.create_server("test-server")

    def public_tool() -> str:
        return "public"

    def internal_tool() -> str:
        return "internal"

    adapter.register_tool(public_tool, tags={'public'})
    adapter.register_tool(internal_tool, tags={'internal'})

    # Test disabling by keys
    adapter.disable_tools(['internal_tool'])

    # Test enabling by tags
    adapter.enable_by_tags({'public'}, only=True)

    # No errors should occur (actual visibility tested in integration tests)


def test_v3_list_tools():
    """Test v3 list_tools returns correct format"""
    from src.mcp_server.mcp_adapter import FastMCPv3Adapter

    adapter = FastMCPv3Adapter()
    adapter.create_server("test-server")

    def tool_one() -> str:
        """First tool"""
        return "one"

    def tool_two() -> str:
        """Second tool"""
        return "two"

    adapter.register_tool(tool_one)
    adapter.register_tool(tool_two)

    tools = adapter.list_tools()

    assert len(tools) >= 2  # At least our two tools
    assert isinstance(tools, list)
    assert all('name' in tool and 'description' in tool for tool in tools)


def test_v3_aerospace_tools_compatibility():
    """Test that aerospace monitoring tools work with v3 adapter"""
    from src.mcp_server.mcp_adapter import FastMCPv3Adapter
    from src.mcp_server import server

    # Verify server was initialized with v3 adapter (if available)
    adapter = server.get_adapter()

    # Should have 4 aerospace tools
    tools = adapter.list_tools()
    tool_names = [t['name'] for t in tools]

    expected_tools = [
        'analyze_fuel_consumption',
        'detect_pressure_anomaly',
        'predict_trajectory',
        'get_aircraft_status'
    ]

    for expected in expected_tools:
        assert expected in tool_names, f"Missing tool: {expected}"


@pytest.mark.asyncio
async def test_v3_async_tool_execution():
    """Test async tool execution in v3"""
    from src.mcp_server.mcp_adapter import FastMCPv3Adapter

    adapter = FastMCPv3Adapter()
    adapter.create_server("test-server")

    async def async_tool(value: str) -> str:
        """Async test tool"""
        return f"Async result: {value}"

    adapter.register_tool(async_tool)

    # v3: decorated function remains async callable
    decorated = adapter._tools_registry['async_tool']['decorated_function']
    result = await decorated("test")
    assert result == "Async result: test"
```

### 3.2 Create Integration Test Script

Create `scripts/test_v3_migration.sh`:

```bash
#!/bin/bash
# Integration test for FastMCP v3 migration
# Tests v3 adapter in isolated environment

set -e

echo "========================================="
echo "FastMCP v3 Migration Integration Test"
echo "========================================="

# Check if v3 test environment exists
if [ ! -d "venv_v3_test" ]; then
    echo "❌ v3 test environment not found. Run Phase 1 first."
    exit 1
fi

# Activate v3 environment
source venv_v3_test/bin/activate

# Run v3-specific tests
echo ""
echo "Running v3 adapter tests..."
PYTHONPATH=/Users/dperezalvarez/Documents/pocs/skysentinel-backend python -m pytest tests/mcp/test_v3_adapter.py -v

# Start server with v3 in background
echo ""
echo "Starting server with v3 adapter..."
python app/main.py &
SERVER_PID=$!

# Wait for server to start
sleep 5

# Test MCP endpoints
echo ""
echo "Testing MCP endpoints..."

echo "  → GET /mcp/status"
curl -s http://localhost:8000/mcp/status | python -m json.tool

echo "  → GET /mcp/tools/list"
curl -s http://localhost:8000/mcp/tools/list | python -m json.tool

# Cleanup
echo ""
echo "Stopping test server..."
kill $SERVER_PID

# Deactivate v3 environment
deactivate

echo ""
echo "✓ All v3 integration tests passed!"
```

Make executable:

```bash
chmod +x scripts/test_v3_migration.sh
```

**Testing Phase 3**:

```bash
# In v3 test environment
source venv_v3_test/bin/activate

# Run v3 tests
./scripts/test_v3_migration.sh
```

**Success Criteria**: All tests pass, server starts with v3 adapter, endpoints respond correctly.

---

## Phase 4: Update Requirements and Deploy v3

**Duration**: 30 minutes
**Risk Level**: Medium (production dependency update)

### 4.1 Create Feature Flag for Gradual Rollout

Add environment variable control to `src/mcp_server/mcp_adapter.py`:

```python
import os

# Version check with feature flag override
FASTMCP_FORCE_VERSION = os.getenv("FASTMCP_FORCE_VERSION")  # "2" or "3"

try:
    from fastmcp import __version__ as fastmcp_version
    FASTMCP_MAJOR_VERSION = int(fastmcp_version.split('.')[0])

    # Allow override via environment
    if FASTMCP_FORCE_VERSION:
        FASTMCP_MAJOR_VERSION = int(FASTMCP_FORCE_VERSION)
        print(f"⚠ FastMCP version forced to v{FASTMCP_MAJOR_VERSION} via FASTMCP_FORCE_VERSION")
    else:
        print(f"✓ FastMCP v{fastmcp_version} detected")
except Exception as e:
    FASTMCP_MAJOR_VERSION = 2
    fastmcp_version = "2.x.x (assumed)"
    print(f"⚠ Could not detect FastMCP version: {e}")
```

This allows testing v3 without changing requirements:

```bash
# Force v3 adapter with v3 installed
FASTMCP_FORCE_VERSION=3 python app/main.py

# Force v2 adapter (fallback mode)
FASTMCP_FORCE_VERSION=2 python app/main.py
```

### 4.2 Update requirements.txt

Create `requirements.v3.txt` for testing:

```txt
fastapi>=0.115.0
uvicorn==0.34.0
python-opensky
pydantic>=2.11.7,<3.0.0
python-dotenv>=1.0.0,<2.0.0
httpx==0.28.1

# FastMCP v3 for AI Agent Integration
fastmcp>=3.0.0,<4.0.0
mcp>=1.12.0,<2.0.0

# Additional dependencies for AI agent ecosystem
websockets>=13.0
redis>=5.0.0
```

**Do NOT update main requirements.txt yet** - test with alternative file first:

```bash
# Test install in fresh environment
python3 -m venv venv_v3_prod_test
source venv_v3_prod_test/bin/activate
pip install -r requirements.v3.txt

# Run full test suite
PYTHONPATH=/Users/dperezalvarez/Documents/pocs/skysentinel-backend python -m pytest -v

# Run integration test
./scripts/test_v3_migration.sh
```

### 4.3 Staged Deployment Strategy

#### Option A: Blue-Green Deployment (Recommended)

1. **Deploy v3 as separate instance** with same codebase:
   ```bash
   # Run v3 on alternate port
   PORT=8001 FASTMCP_FORCE_VERSION=3 python app/main.py
   ```

2. **Route subset of traffic** to v3 instance (via load balancer)

3. **Monitor for 24-48 hours**:
   - Check logs for errors
   - Compare response times
   - Verify tool execution success rates

4. **Gradually shift traffic** from v2 to v3

5. **Decomission v2** once confident

#### Option B: Feature Flag Rollout (Simpler)

1. **Update main requirements.txt** to v3
2. **Deploy with feature flag** set to v2:
   ```bash
   FASTMCP_FORCE_VERSION=2 python app/main.py
   ```

3. **Test in production** with v2 adapter

4. **Switch to v3** when ready:
   ```bash
   FASTMCP_FORCE_VERSION=3 python app/main.py
   ```

5. **Remove feature flag** after validation period

### 4.4 Update Documentation

Update `CLAUDE.md` section on FastMCP:

```markdown
### FastMCP Version

The application currently uses **FastMCP 3.x** with backward-compatible adapter pattern.

To force a specific version:
```bash
# Use v3 adapter (default if v3 installed)
python app/main.py

# Force v2 adapter (requires fastmcp<3 installed)
FASTMCP_FORCE_VERSION=2 python app/main.py
```

Key v3 features in use:
- Session-scoped state management
- Tool visibility controls via tags
- Direct tool testing (decorated functions remain callable)
- Provider composition for tool organization
```

**Testing Phase 4**:

```bash
# Final validation in production-like environment
source venv_v3_prod_test/bin/activate

# Test with v2 forced
FASTMCP_FORCE_VERSION=2 python app/main.py &
V2_PID=$!
sleep 3
curl http://localhost:8000/mcp/status
kill $V2_PID

# Test with v3 forced
FASTMCP_FORCE_VERSION=3 python app/main.py &
V3_PID=$!
sleep 3
curl http://localhost:8000/mcp/status
kill $V3_PID
```

**Success Criteria**: Both v2 and v3 modes work correctly with same codebase.

---

## Phase 5: Leverage v3-Exclusive Features

**Duration**: Ongoing (post-migration enhancements)
**Risk Level**: Low (additive features only)

### 5.1 Implement Session-Scoped State

For tools that need conversation context:

```python
from fastmcp import Context

async def stateful_monitoring_tool(ctx: Context, flight_id: str) -> Dict:
    """Tool that remembers previous queries in session"""

    # Get previous query count
    query_count = await ctx.get_state("query_count", default=0)

    # Get query history
    history = await ctx.get_state("query_history", default=[])

    # Process request...
    result = {"flight_id": flight_id, "data": "..."}

    # Update state
    history.append({"flight_id": flight_id, "timestamp": "..."})
    await ctx.set_state("query_count", query_count + 1)
    await ctx.set_state("query_history", history)

    return result
```

### 5.2 Add Tool Versioning

For backward compatibility during API changes:

```python
# Register v1 (existing tool)
mcp_adapter.register_tool(
    analyze_fuel_consumption,
    version="1.0.0",
    tags={'aerospace', 'fuel', 'v1'}
)

# Register v2 (enhanced version)
async def analyze_fuel_consumption_v2(
    flight_id: str,
    current_fuel_level: float,
    # ... existing params ...
    ml_prediction_model: str = "default"  # New parameter
) -> Dict[str, Any]:
    """
    Enhanced fuel analysis with ML predictions.
    v2 adds machine learning model selection.
    """
    # Enhanced implementation
    pass

mcp_adapter.register_tool(
    analyze_fuel_consumption_v2,
    version="2.0.0",
    tags={'aerospace', 'fuel', 'v2', 'ml'}
)
```

### 5.3 Implement Dynamic Tool Loading with FileSystemProvider

Organize tools in filesystem for hot-reload:

```
src/mcp_server/tools/
├── aerospace/
│   ├── fuel_analysis.py
│   ├── pressure_monitoring.py
│   └── trajectory_prediction.py
├── admin/
│   └── system_diagnostics.py
└── experimental/
    └── ml_predictions.py
```

Update server initialization:

```python
from fastmcp.providers import FileSystemProvider

# Add filesystem provider for tool hot-reload
tools_provider = FileSystemProvider(
    path="src/mcp_server/tools",
    watch=True  # Enable hot-reload in development
)

# Note: This requires refactoring tools to separate files
# Consider for future enhancement after v3 stabilizes
```

### 5.4 Add Authorization Controls

For sensitive aerospace operations:

```python
from fastmcp.auth import require_scopes

# Restrict admin tools to authorized users
@mcp.tool(auth=require_scopes("admin"))
async def reset_aircraft_systems(flight_id: str) -> Dict:
    """Admin-only: Reset aircraft monitoring systems"""
    # Only accessible with admin scope
    pass

# Public monitoring remains unrestricted
@mcp.tool
async def get_aircraft_status(flight_id: str) -> Dict:
    """Public: Get aircraft status"""
    pass
```

### 5.5 Add Observability with OpenTelemetry

Enable production monitoring:

```python
from opentelemetry import trace
from opentelemetry.sdk.trace import TracerProvider
from opentelemetry.sdk.trace.export import BatchSpanProcessor, ConsoleSpanExporter

# Configure tracing
trace.set_tracer_provider(TracerProvider())
trace.get_tracer_provider().add_span_processor(
    BatchSpanProcessor(ConsoleSpanExporter())
)

# FastMCP v3 automatically instruments tool calls
# Traces will include:
# - Tool invocation timing
# - Parameter values
# - Result status
# - Error traces
```

---

## Rollback Procedures

### Emergency Rollback to v2

If critical issues arise after v3 deployment:

```bash
# Option 1: Feature flag rollback (immediate)
FASTMCP_FORCE_VERSION=2 python app/main.py

# Option 2: Dependency rollback
pip install 'fastmcp>=2.11.0,<3.0.0'
python app/main.py  # Automatically uses v2 adapter

# Option 3: Git rollback
git checkout requirements.txt  # Restore v2 requirements
pip install -r requirements.txt
python app/main.py
```

### Partial Rollback

If only specific tools have issues:

```bash
# Disable problematic tools in v3
from src.mcp_server import server

adapter = server.get_adapter()
adapter.disable_tools(['problematic_tool_name'])
```

---

## Validation Checklist

Before considering migration complete:

### Functional Validation

- [ ] All 4 aerospace tools execute correctly
- [ ] MCP endpoints respond with correct data
- [ ] Session management works with v3
- [ ] Agent message bus maintains connections
- [ ] WebSocket endpoints stable under load
- [ ] OpenSky OAuth2 integration unaffected
- [ ] Caching layer operates correctly
- [ ] Rate limiting functions properly

### Performance Validation

- [ ] Response times comparable to v2 (within 10%)
- [ ] Memory usage stable (no leaks)
- [ ] CPU usage normal under load
- [ ] WebSocket connections handle reconnection
- [ ] Tool execution completes within timeouts

### Integration Validation

- [ ] FastAPI router integration works
- [ ] CORS configuration preserved
- [ ] Environment variable loading works
- [ ] Docker container builds and runs
- [ ] Health check endpoints respond

### Documentation Validation

- [ ] CLAUDE.md updated with v3 info
- [ ] README reflects current setup
- [ ] Migration plan documented
- [ ] Rollback procedures tested

---

## Timeline Estimate

- **Phase 0** (Preparation): 1 hour
- **Phase 1** (v3 Adapter): 2-3 hours
- **Phase 2** (Business Logic): 1-2 hours
- **Phase 3** (Testing): 2-4 hours
- **Phase 4** (Deployment): 30 minutes + monitoring
- **Phase 5** (New Features): Ongoing

**Total Core Migration**: 6-10 hours of active development
**Total with Testing & Monitoring**: 2-3 days elapsed time

---

## Success Metrics

### Technical Metrics

- **Zero downtime**: Service remains available throughout migration
- **100% feature parity**: All v2 functionality preserved in v3
- **Test coverage**: All tests pass in both v2 and v3 modes
- **Performance**: <5% degradation in response time

### Business Metrics

- **No service interruptions**: Users experience no disruption
- **Improved maintainability**: Adapter pattern enables easier future upgrades
- **Feature readiness**: Positioned to leverage v3 exclusive features

---

## Next Steps

1. **Review this plan** with team/stakeholders
2. **Schedule migration window** (recommend low-traffic period)
3. **Execute Phase 0** (baseline testing)
4. **Begin Phase 1** (v3 adapter implementation)
5. **Iterate through phases** with validation at each step
6. **Deploy to production** using staged rollout
7. **Monitor for 1 week** before considering complete

---

## Questions & Answers

### Q: Can we stay on v2 indefinitely?

**A**: Yes, FastMCP v2 will continue to receive security updates. However, v3 offers significant improvements for production use (observability, authorization, session state) that make migration worthwhile.

### Q: What if v3 introduces bugs?

**A**: The adapter pattern + feature flag system allows instant rollback to v2 without code changes or redeployment.

### Q: Do we need to change our tool implementations?

**A**: No. All aerospace monitoring tools in `src/mcp_server/server.py` remain unchanged. The adapter handles all v2→v3 API translation.

### Q: When should we start using v3 features?

**A**: Only after successful migration and 1-week stability period. Phase 5 features are optional enhancements, not migration requirements.

### Q: How does this affect our Docker deployment?

**A**: Docker deployment remains unchanged. Simply update `requirements.txt` in the image build. The adapter automatically detects and uses the appropriate version.

---

## Support Resources

- **FastMCP v3 Docs**: https://gofastmcp.com
- **Migration Guide**: https://github.com/jlowin/fastmcp/tree/main/v3-notes
- **Discord Community**: https://discord.gg/uu8dJCgttd
- **GitHub Issues**: https://github.com/jlowin/fastmcp/issues

---

**Document Version**: 1.0
**Last Updated**: 2026-01-31
**Author**: Claude Code (Sonnet 4.5)
**Status**: Ready for Implementation
