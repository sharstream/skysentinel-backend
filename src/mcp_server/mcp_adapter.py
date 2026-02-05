"""
MCP Abstraction Layer
Isolates FastMCP-specific code to ease version migration from v2 to v3

This adapter pattern allows seamless migration when FastMCP 3.0 is released
without requiring changes to tool definitions or business logic.
"""
import os
from typing import Callable, Any, Dict, List, Optional
from abc import ABC, abstractmethod

# Feature flag for version override (supports gradual rollout)
FASTMCP_FORCE_VERSION = os.getenv("FASTMCP_FORCE_VERSION")  # "2" or "3"

# Version check for future migration preparation
try:
    from fastmcp import __version__ as fastmcp_version
    FASTMCP_MAJOR_VERSION = int(fastmcp_version.split('.')[0])

    # Allow override via environment variable
    if FASTMCP_FORCE_VERSION:
        FASTMCP_MAJOR_VERSION = int(FASTMCP_FORCE_VERSION)
        print(f"⚠ FastMCP version forced to v{FASTMCP_MAJOR_VERSION} via FASTMCP_FORCE_VERSION")
    else:
        print(f"✓ FastMCP v{fastmcp_version} detected")
except Exception as e:
    FASTMCP_MAJOR_VERSION = 2
    fastmcp_version = "2.x.x (assumed)"
    print(f"⚠ Could not detect FastMCP version: {e}")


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

    # v3-specific methods with default no-op implementations for v2 compatibility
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
    def add_provider(self, provider: Any) -> None:
        """Add a provider to the MCP server (v3 specific)"""
        pass  # No-op for v2 adapter


class FastMCPv2Adapter(MCPServerAdapter):
    """FastMCP 2.x implementation"""
    
    def __init__(self):
        from fastmcp import FastMCP
        self.FastMCP = FastMCP
        self._server = None
        self._tools_registry = {}  # Track registered tools
    
    def create_server(self, name: str) -> Any:
        """Create FastMCP 2.x server instance"""
        self._server = self.FastMCP(name)
        print(f"✓ FastMCP v2 server '{name}' created")
        return self._server
    
    def register_tool(self, func: Callable, **kwargs) -> None:
        """
        Register a tool using v2.x decorator pattern

        Note: v2 doesn't use tags/version for visibility control, but we store
        them in the registry for consistency and future v3 compatibility.
        """
        if self._server:
            tool_name = func.__name__

            # Extract metadata (even though v2 doesn't use it for visibility)
            tags = kwargs.get('tags', set())
            version = kwargs.get('version')

            # Store tool metadata
            self._tools_registry[tool_name] = {
                'name': tool_name,
                'description': func.__doc__ or '',
                'function': func,
                'tags': tags,
                'version': version
            }

            # Use v2.x tool decorator (ignores tags/version)
            decorated_func = self._server.tool()(func)
            print(f"  ✓ Tool registered: {tool_name}")
    
    def get_tool_definition(self, tool_name: str) -> Optional[Dict]:
        """Get tool definition from v2 registry"""
        return self._tools_registry.get(tool_name)
    
    def list_tools(self) -> List[Dict]:
        """List all registered tools (lightweight catalog)"""
        result = []
        for tool in self._tools_registry.values():
            # Extract first non-empty line from docstring for description
            desc = tool['description'] or ''
            first_line = ''
            for line in desc.split('\n'):
                stripped = line.strip()
                if stripped:
                    first_line = stripped
                    break
            result.append({
                'name': tool['name'],
                'description': first_line
            })
        return result
    
    def run_server(self, **kwargs) -> None:
        """Start the FastMCP v2 server"""
        if self._server:
            print(f"✓ Starting FastMCP v2 server with {len(self._tools_registry)} tools...")
            self._server.run(**kwargs)
    def add_provider(self, provider: Any) -> None:
        """
        FastMCP v2 doesn't have a formal provider system like v3,
        but we can check if it has a way to register resources or similar.
        For now, this is a no-op to maintain compatibility.
        """
        print(f"⚠ FastMCP v2 does not supported providers. Provider {type(provider).__name__} ignored.")


class FastMCPv3Adapter(MCPServerAdapter):
    """
    FastMCP 3.x implementation
    Handles v3 API changes while maintaining compatible interface

    Key v3 changes:
    - Decorators now return callable functions (not wrapper objects)
    - State methods require async/await
    - Visibility controlled via enable()/disable() methods
    - Server creation uses explicit name= parameter
    """

    def __init__(self):
        from fastmcp import FastMCP
        self.FastMCP = FastMCP
        self._server = None
        self._tools_registry = {}  # Track registered tools
        print("✓ FastMCPv3Adapter initialized")

    def create_server(self, name: str) -> Any:
        """
        Create FastMCP 3.x server instance
        v3: name parameter is now explicit keyword argument
        """
        # v3: name parameter should be explicit
        self._server = self.FastMCP(name=name)
        print(f"✓ FastMCP v3 server '{name}' created")
        return self._server

    def register_tool(self, func: Callable, **kwargs) -> None:
        """
        Register a tool using v3.x decorator pattern

        v3 Changes:
        - Decorators now return callable functions (not wrapper objects)
        - Support for version, timeout, auth, tags parameters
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
        def extract_first_line(desc: str) -> str:
            """Extract first non-empty line from docstring"""
            for line in (desc or '').split('\n'):
                stripped = line.strip()
                if stripped:
                    return stripped
            return ''

        # v3: Prefer internal registry for synchronous tool listing
        # This avoids async/await issues with server.list_tools() in sync contexts
        if self._tools_registry:
            return [
                {
                    'name': tool['name'],
                    'description': extract_first_line(tool['description'])
                }
                for tool in self._tools_registry.values()
            ]
            
        # Fallback to server if registry is empty
        if self._server:
            try:
                # Note: list_tools() might be async in some FastMCP v3 versions
                import inspect
                tools_result = self._server.list_tools()
                
                # If we're lucky it's a list (some v3 betas), if not it's handled by registry above
                if not inspect.iscoroutine(tools_result):
                    return [
                        {
                            'name': tool.name,
                            'description': extract_first_line(tool.description or tool.docstring)
                        }
                        for tool in tools_result
                    ]
            except Exception as e:
                pass
        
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
    def add_provider(self, provider: Any) -> None:
        """
        v3: Add a provider to the server.
        Supports SkillsDirectoryProvider and others.
        """
        if self._server:
            try:
                self._server.add_provider(provider)
                print(f"✓ Added provider: {type(provider).__name__}")
            except Exception as e:
                print(f"❌ Error adding provider {type(provider).__name__}: {e}")


def get_mcp_adapter() -> MCPServerAdapter:
    """
    Factory function to get appropriate MCP adapter based on installed version.
    Automatically switches to v3 adapter when available.
    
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
        return FastMCPv3Adapter()
    else:
        raise ValueError(
            f"Unsupported FastMCP version: {fastmcp_version}. "
            "Please install fastmcp>=2.11.0,<3.0.0"
        )

