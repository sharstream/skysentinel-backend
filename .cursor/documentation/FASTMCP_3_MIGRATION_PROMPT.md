# FastMCP 2.0 → 3.0 Migration Prompt
## Specialized AI Assistant Instructions for Zero-Breaking Migration

---

## Context
You are assisting with migrating a FastMCP 2.0 codebase to FastMCP 3.0 with **minimal breaking changes**. FastMCP 3.0 introduces a new architecture based on **Components**, **Providers**, and **Transforms**, but is designed to be largely backward-compatible for most use cases.

---

## Core Architectural Changes (Conceptual Understanding)

### FastMCP 2.0 Architecture
- **Flat decorator-based model**: Tools, resources, and prompts were registered via decorators (`@mcp.tool()`, `@mcp.resource()`, etc.)
- **Monolithic server**: All logic lived in a single server instance
- **Limited composability**: Mounting sub-servers or proxying remote servers required custom glue code

### FastMCP 3.0 Architecture
FastMCP 3.0 is built on three core primitives:

1. **Components**: The exposed elements (tools, resources, prompts)
   - Have names, schemas, metadata, and behavior
   - FastMCP auto-generates schemas and validation from Python functions

2. **Providers**: Dynamically source components from various origins
   - `LocalProvider`: Components from decorated Python functions (default, implicit)
   - `FileSystemProvider`: Components from files on disk (with hot reload)
   - `OpenAPIProvider`: Components from OpenAPI specs
   - `FastMCPProvider`: Components from other FastMCP servers
   - `ProxyProvider`: Components from remote MCP servers

3. **Transforms**: Middleware that modifies components as they flow to clients
   - Can rename, namespace, filter, or control visibility
   - Applied at **provider-level** (affects one provider) or **server-level** (affects all providers)
   - Examples: `Namespace`, `ToolTransform`, `Enabled`, `ResourcesAsTools`, `PromptsAsTools`

---

## Migration Steps (Minimal Breaking Changes)

### Step 1: Update Import Statement (REQUIRED)
This is the **primary change** for most servers.

**Before (v2.x):**
```python
from mcp.server.fastmcp import FastMCP
```

**After (v3.0):**
```python
from fastmcp import FastMCP
```

### Step 2: Replace WSTransport (If Used)
`WSTransport` has been removed. Use `StreamableHttpTransport` instead.

**Before (v2.x):**
```python
from mcp.server.fastmcp import WSTransport
```

**After (v3.0):**
```python
from fastmcp import StreamableHttpTransport
```

### Step 3: Explicit Auth Provider Configuration (If Used)
Auth providers no longer auto-load from environment variables. You must read config explicitly.

**Before (v2.x):**
```python
# Auth provider automatically loaded from env vars
mcp = FastMCP("My Server", auth_provider=MyAuthProvider())
```

**After (v3.0):**
```python
import os
from fastmcp import FastMCP

# Explicitly read environment variables
api_key = os.getenv("MY_API_KEY")
mcp = FastMCP("My Server", auth_provider=MyAuthProvider(api_key=api_key))
```

### Step 4: Update Dependencies
Update `pyproject.toml`, `requirements.txt`, or `setup.py`:

**Before:**
```toml
[tool.poetry.dependencies]
mcp = "^2.0.0"
```

**After:**
```toml
[tool.poetry.dependencies]
fastmcp = "^3.0.0"
```

Or for `requirements.txt`:
```
fastmcp>=3.0.0
```

---

## Advanced Migration Patterns (Optional Enhancements)

### Pattern 1: Leverage FileSystemProvider for Hot Reload
If you have tools defined in separate files, use `FileSystemProvider` for automatic hot reloading during development.

**Example:**
```python
from fastmcp import FastMCP
from fastmcp.providers import FileSystemProvider

mcp = FastMCP("My Server")

# Add tools from a directory with hot reload
fs_provider = FileSystemProvider(path="./tools")
mcp.add_provider(fs_provider)
```

### Pattern 2: Mount Sub-Servers with Namespacing
In v2.x, mounting sub-servers was complex. In v3.0, it's a simple composition of `FastMCPProvider` + `Namespace` transform.

**Example:**
```python
from fastmcp import FastMCP

main_server = FastMCP("Main Server")
sub_server = FastMCP("Sub Server")

# Mount sub-server under "api" namespace
# This automatically creates a FastMCPProvider with Namespace transform
main_server.mount(sub_server, namespace="api")
```

**Result:** Tools from `sub_server` will be prefixed with `api_` (e.g., `api_get_user`).

### Pattern 3: Proxy Remote MCP Servers
Expose components from a remote MCP server as if they were local.

**Example:**
```python
from fastmcp import FastMCP
from fastmcp.providers import ProxyProvider

mcp = FastMCP("Proxy Server")

# Proxy a remote MCP server
proxy = ProxyProvider(url="https://remote-mcp-server.com")
mcp.add_provider(proxy)
```

### Pattern 4: Transform Tool Schemas (Rename, Modify Descriptions)
Use `ToolTransform` to modify tool schemas without changing source code.

**Example:**
```python
from fastmcp import FastMCP
from fastmcp.transforms import ToolTransform

mcp = FastMCP("My Server")

# Define a tool
@mcp.tool()
def get_user(user_id: int) -> dict:
    """Fetch user by ID"""
    return {"id": user_id, "name": "Alice"}

# Transform the tool schema
def rename_tool(tool):
    if tool.name == "get_user":
        tool.name = "fetch_user_by_id"
        tool.description = "Retrieve user details by their unique ID"
    return tool

mcp.add_transform(ToolTransform(rename_tool))
```

### Pattern 5: Filter Components by Tags or Criteria
Create a custom transform to filter components.

**Example:**
```python
from fastmcp import FastMCP
from fastmcp.transforms import Transform

class TagFilter(Transform):
    def __init__(self, required_tags):
        self.required_tags = required_tags
    
    def transform_tools(self, tools):
        return [
            tool for tool in tools 
            if any(tag in tool.metadata.get("tags", []) for tag in self.required_tags)
        ]

mcp = FastMCP("My Server")

@mcp.tool(metadata={"tags": ["public"]})
def public_tool():
    pass

@mcp.tool(metadata={"tags": ["internal"]})
def internal_tool():
    pass

# Only expose public tools
mcp.add_transform(TagFilter(required_tags=["public"]))
```

### Pattern 6: Conditional Visibility with `Enabled` Transform
Control which components are visible at runtime.

**Example:**
```python
from fastmcp import FastMCP
from fastmcp.transforms import Enabled

mcp = FastMCP("My Server")

# Only enable tools if user is admin
def is_admin(context):
    return context.user.role == "admin"

mcp.add_transform(Enabled(condition=is_admin))
```

---

## Migration Checklist

- [ ] Update import statement: `from fastmcp import FastMCP`
- [ ] Replace `WSTransport` with `StreamableHttpTransport` (if used)
- [ ] Explicitly configure auth providers (if used)
- [ ] Update dependencies to `fastmcp>=3.0.0`
- [ ] Test all existing tools, resources, and prompts
- [ ] (Optional) Refactor to use Providers for better composability
- [ ] (Optional) Add Transforms for namespacing, filtering, or schema modification
- [ ] (Optional) Enable hot reload with `FileSystemProvider` for development
- [ ] (Optional) Add OpenTelemetry for production observability

---

## Testing Strategy

### 1. Unit Tests
Ensure all decorated functions still work:
```python
def test_tool_execution():
    result = my_tool(arg1="value")
    assert result == expected_output
```

### 2. Integration Tests
Test the full MCP server:
```python
from fastmcp.testing import MCPTestClient

def test_server():
    client = MCPTestClient(mcp)
    response = client.call_tool("my_tool", {"arg1": "value"})
    assert response.success
```

### 3. Manual Testing with MCP Inspector
FastMCP 3.0 includes a built-in inspector:
```bash
fastmcp dev my_server.py
```

---

## Common Pitfalls

### Pitfall 1: Forgetting to Update Import
**Error:** `ModuleNotFoundError: No module named 'mcp.server.fastmcp'`
**Fix:** Change `from mcp.server.fastmcp import FastMCP` to `from fastmcp import FastMCP`

### Pitfall 2: Using WSTransport
**Error:** `ImportError: cannot import name 'WSTransport' from 'fastmcp'`
**Fix:** Replace with `StreamableHttpTransport`

### Pitfall 3: Assuming Auth Providers Auto-Load
**Error:** Auth provider fails silently or raises `KeyError`
**Fix:** Explicitly read environment variables and pass to auth provider

### Pitfall 4: Over-Engineering with Transforms
**Warning:** Don't use transforms unless you need them. For simple servers, the decorator pattern is sufficient.

---

## When to Use Each Provider

| Provider | Use Case |
|----------|----------|
| `LocalProvider` (default) | Tools defined via decorators in your main server file |
| `FileSystemProvider` | Tools in separate files, need hot reload during development |
| `OpenAPIProvider` | Exposing an existing REST API as MCP tools |
| `FastMCPProvider` | Mounting another FastMCP server as a sub-server |
| `ProxyProvider` | Proxying a remote MCP server |

---

## When to Use Transforms

| Transform | Use Case |
|-----------|----------|
| `Namespace` | Prevent naming conflicts when mounting sub-servers |
| `ToolTransform` | Rename tools or modify schemas without changing source code |
| `Enabled` | Conditional visibility based on user role or context |
| `TagFilter` (custom) | Filter components by metadata tags |
| `ResourcesAsTools` | Expose resources to clients that only support tools |
| `PromptsAsTools` | Expose prompts to clients that only support tools |

---

## Example: Complete Migration (Before & After)

### Before (FastMCP 2.0)
```python
from mcp.server.fastmcp import FastMCP

mcp = FastMCP("My Server")

@mcp.tool()
def get_user(user_id: int) -> dict:
    """Fetch user by ID"""
    return {"id": user_id, "name": "Alice"}

@mcp.resource("config://settings")
def get_settings():
    return {"theme": "dark"}

if __name__ == "__main__":
    mcp.run()
```

### After (FastMCP 3.0 - Minimal Changes)
```python
from fastmcp import FastMCP  # ← Only change needed!

mcp = FastMCP("My Server")

@mcp.tool()
def get_user(user_id: int) -> dict:
    """Fetch user by ID"""
    return {"id": user_id, "name": "Alice"}

@mcp.resource("config://settings")
def get_settings():
    return {"theme": "dark"}

if __name__ == "__main__":
    mcp.run()
```

### After (FastMCP 3.0 - With Enhancements)
```python
from fastmcp import FastMCP
from fastmcp.providers import FileSystemProvider
from fastmcp.transforms import Namespace

mcp = FastMCP("My Server")

# Add tools from filesystem with hot reload
fs_provider = FileSystemProvider(path="./tools")
mcp.add_provider(fs_provider)

# Mount a sub-server under "admin" namespace
admin_server = FastMCP("Admin Server")
mcp.mount(admin_server, namespace="admin")

@mcp.tool()
def get_user(user_id: int) -> dict:
    """Fetch user by ID"""
    return {"id": user_id, "name": "Alice"}

@mcp.resource("config://settings")
def get_settings():
    return {"theme": "dark"}

if __name__ == "__main__":
    mcp.run()
```

---

## AI Assistant Instructions

When helping a user migrate from FastMCP 2.0 to 3.0:

1. **Start with the minimal migration** (import statement only)
2. **Test thoroughly** before suggesting advanced patterns
3. **Only introduce Providers/Transforms if the user has a specific need** (e.g., hot reload, namespacing, filtering)
4. **Explain the "why"** behind each change, not just the "how"
5. **Provide code diffs** to show exactly what changed
6. **Warn about breaking changes** (WSTransport, auth providers)
7. **Suggest testing with MCP Inspector** before deploying to production

---

## Additional Resources

- **Official Upgrade Guide**: https://gofastmcp.com/upgrade-guide
- **FastMCP 3.0 Documentation**: https://gofastmcp.com/
- **Component Architecture Deep Dive**: https://jlowin.dev/fastmcp-3
- **GitHub Repository**: https://github.com/jlowin/fastmcp

---

## Version Compatibility Matrix

| FastMCP Version | Python Version | MCP Protocol Version | Breaking Changes |
|----------------|----------------|---------------------|------------------|
| 2.x | 3.8+ | 1.0 | N/A |
| 3.0 | 3.9+ | 1.0 | Import statement, WSTransport, Auth providers |

---

**Last Updated**: January 31, 2026
**Prompt Version**: 1.0.0
