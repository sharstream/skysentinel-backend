# FastMCP v3 Migration Quick Start

This is a condensed quick-reference guide for migrating from FastMCP 2.x to 3.0. For the complete migration plan, see `FASTMCP_MIGRATION_PLAN.md`.

---

## Pre-Flight Checklist

Before starting the migration:

```bash
# 1. Check current compatibility
python scripts/check_fastmcp_compatibility.py

# 2. Run baseline tests
source venv/bin/activate
pytest -v

# 3. Create feature branch
git checkout -b feature/fastmcp-v3-migration
```

---

## Quick Migration Steps

### 1. Create Test Environment (5 minutes)

```bash
# Create isolated v3 environment
python3 -m venv venv_v3_test
source venv_v3_test/bin/activate

# Install FastMCP v3
pip install fastmcp==3.0.0b1
pip install -r requirements.txt

# Test adapter detection
python -c "from src.mcp_server.mcp_adapter import get_mcp_adapter; print(get_mcp_adapter().__class__.__name__)"
```

**Expected output**: `FastMCPv3Adapter`

### 2. Update Adapter Implementation (30 minutes)

The `FastMCPv3Adapter` class in `src/mcp_server/mcp_adapter.py` needs implementation. Key changes:

```python
class FastMCPv3Adapter(MCPServerAdapter):
    def create_server(self, name: str) -> Any:
        # v3: explicit name parameter
        self._server = self.FastMCP(name=name)
        return self._server

    def register_tool(self, func: Callable, **kwargs) -> None:
        # v3: decorator returns function, not component
        decorated_func = self._server.tool(**kwargs)(func)
        # decorated_func is now directly callable

    def enable_tools(self, tool_names: List[str]) -> None:
        # v3: new visibility system
        keys = {f"tool:{name}" for name in tool_names}
        self._server.enable(keys=keys)
```

Full implementation provided in `FASTMCP_MIGRATION_PLAN.md` Phase 1.

### 3. Test Both Versions (15 minutes)

```bash
# Test v2 (production)
source venv/bin/activate
python app/main.py &
PID=$!
curl http://localhost:8000/mcp/tools/list
kill $PID

# Test v3 (migration)
source venv_v3_test/bin/activate
python app/main.py &
PID=$!
curl http://localhost:8000/mcp/tools/list
kill $PID
```

### 4. Add Feature Flag (10 minutes)

In `src/mcp_server/mcp_adapter.py`:

```python
import os

FASTMCP_FORCE_VERSION = os.getenv("FASTMCP_FORCE_VERSION")

if FASTMCP_FORCE_VERSION:
    FASTMCP_MAJOR_VERSION = int(FASTMCP_FORCE_VERSION)
    print(f"⚠ Forced to v{FASTMCP_MAJOR_VERSION}")
```

Test version switching:

```bash
# Run with v2
FASTMCP_FORCE_VERSION=2 python app/main.py

# Run with v3
FASTMCP_FORCE_VERSION=3 python app/main.py
```

### 5. Deploy to Production (staged)

**Option A: Blue-Green Deployment**

```bash
# Start v3 on alternate port
PORT=8001 FASTMCP_FORCE_VERSION=3 python app/main.py

# Route test traffic, monitor, then switch
```

**Option B: Feature Flag Rollout**

```bash
# Deploy with v3 installed but v2 active
FASTMCP_FORCE_VERSION=2 python app/main.py

# When ready, switch to v3
FASTMCP_FORCE_VERSION=3 python app/main.py
```

---

## Key Differences v2 → v3

| Feature | v2 Behavior | v3 Behavior |
|---------|-------------|-------------|
| **Decorator returns** | Component object | Callable function |
| **State methods** | Sync (`ctx.get_state()`) | Async (`await ctx.get_state()`) |
| **Visibility** | `@mcp.tool(enabled=False)` | `mcp.disable(keys=["tool:name"])` |
| **Server creation** | `FastMCP("name")` | `FastMCP(name="name")` |
| **Tool listing** | Returns dict | Returns list |

---

## Emergency Rollback

If issues arise:

```bash
# Option 1: Feature flag (instant)
FASTMCP_FORCE_VERSION=2 python app/main.py

# Option 2: Dependency rollback
pip install 'fastmcp>=2.11.0,<3.0.0'
python app/main.py

# Option 3: Git rollback
git checkout requirements.txt
pip install -r requirements.txt
```

---

## Validation Commands

```bash
# Check adapter version
python -c "from src.mcp_server.mcp_adapter import FASTMCP_MAJOR_VERSION; print(f'Adapter: v{FASTMCP_MAJOR_VERSION}')"

# List tools
curl http://localhost:8000/mcp/tools/list | jq '.tools[] | .name'

# Check MCP status
curl http://localhost:8000/mcp/status | jq '.'

# Run tests
pytest tests/mcp/ -v
```

---

## New v3 Features to Explore (Optional)

After successful migration:

1. **Session state**: `await ctx.get_state()` / `await ctx.set_state()`
2. **Tool versioning**: `@mcp.tool(version="2.0.0")`
3. **Authorization**: `@mcp.tool(auth=require_scopes("admin"))`
4. **Hot-reload**: `fastmcp run --reload`
5. **Tag-based visibility**: `mcp.enable_by_tags({"public"}, only=True)`

---

## Support Resources

- **Full migration plan**: `FASTMCP_MIGRATION_PLAN.md`
- **Compatibility checker**: `python scripts/check_fastmcp_compatibility.py`
- **FastMCP docs**: https://gofastmcp.com
- **Blog post**: https://jlowin.dev/blog/fastmcp-3
- **Discord**: https://discord.gg/uu8dJCgttd

---

## Common Issues & Solutions

### Issue: Adapter imports fail

```bash
# Solution: Ensure proper Python path
PYTHONPATH=/Users/dperezalvarez/Documents/pocs/skysentinel-backend python -c "from src.mcp_server.mcp_adapter import get_mcp_adapter"
```

### Issue: v3 adapter raises NotImplementedError

**Solution**: The `FastMCPv3Adapter` class needs implementation (see Phase 1 in full plan).

### Issue: Tools not appearing in list

```bash
# Debug tool registration
python -c "from src.mcp_server.server import get_adapter; print(get_adapter().list_tools())"
```

### Issue: Version mismatch between installed and detected

```bash
# Check both
pip show fastmcp  # Installed version
python -c "from fastmcp import __version__; print(__version__)"  # Detected version
```

---

**Total migration time**: 1-2 hours for basic implementation + testing
**Recommended testing period**: 1 week monitoring before full rollout

For detailed phase-by-phase instructions, see `FASTMCP_MIGRATION_PLAN.md`.
