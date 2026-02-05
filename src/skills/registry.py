"""
Skill Registry for Aerospace Monitoring - FastMCP v3 Optimized
Implements progressive disclosure pattern using FastMCP v3 Skills Provider

Skills are now stored as Markdown files in src/skills/capabilities/ and exposed
as MCP Resources. This allows clients like Claude Code and Cursor to discover
and learn these capabilities automatically.
"""
import os
from pathlib import Path
from typing import Dict, List, Optional, Any
from pydantic import BaseModel


class Skill(BaseModel):
    """
    Represents a procedural skill for aerospace monitoring
    
    Attributes:
        skill_id: Unique identifier
        name: Human-readable name
        description: Short description
        full_instructions: Complete procedural knowledge
        category: Skill category
        prerequisites: List of skill IDs required
        context_tokens: Estimated token cost
    """
    skill_id: str
    name: str
    description: str
    full_instructions: str
    category: str
    prerequisites: List[str] = []
    context_tokens: int


class SkillRegistry:
    """
    Enhanced Registry for aerospace monitoring skills
    
    Now acts as both a local registry and a factory for FastMCP SkillsProviders.
    Source of truth is shifted to the filesystem (SKILL.md files).
    """
    
    def __init__(self, skills_dir: Optional[str] = None):
        if skills_dir is None:
            # Default to the capabilities directory
            base_path = Path(__file__).parent
            self.skills_dir = base_path / "capabilities"
        else:
            self.skills_dir = Path(skills_dir)
            
        self._skills: Dict[str, Skill] = {}
        self._load_from_filesystem()
    
    def _load_from_filesystem(self):
        """Load skills from the SKILL.md files in the capabilities directory"""
        if not self.skills_dir.exists():
            print(f"⚠ Skills directory not found: {self.skills_dir}")
            return

        print(f"🔍 Loading skills from {self.skills_dir}...")
        
        for skill_path in self.skills_dir.iterdir():
            if skill_path.is_dir():
                skill_md = skill_path / "SKILL.md"
                if skill_md.exists():
                    self._parse_skill_file(skill_path.name, skill_md)
        
        print(f"✓ Synchronized {len(self._skills)} skills from filesystem")

    def _parse_skill_file(self, skill_id: str, file_path: Path):
        """Parse SKILL.md file with YAML frontmatter"""
        content = file_path.read_text()
        
        # Simple frontmatter parser
        import yaml
        parts = content.split('---', 2)
        
        metadata = {}
        instructions = content
        
        if len(parts) >= 3:
            try:
                metadata = yaml.safe_load(parts[1])
                instructions = parts[2].strip()
            except Exception as e:
                print(f"⚠ Error parsing frontmatter for {skill_id}: {e}")
        
        # Get name from the first H1 header or use skill_id
        name = skill_id.replace('_', ' ').title()
        for line in instructions.split('\n'):
            if line.startswith('# '):
                name = line[2:].strip()
                break
        
        self._skills[skill_id] = Skill(
            skill_id=skill_id,
            name=name,
            description=metadata.get('description', 'No description available'),
            full_instructions=instructions,
            category=metadata.get('category', 'general'),
            prerequisites=metadata.get('prerequisites', []),
            context_tokens=metadata.get('context_tokens', 200)
        )

    def get_skills_provider(self) -> Any:
        """
        Produce a FastMCP SkillsDirectoryProvider for this registry.
        Requires FastMCP 3.0+
        """
        try:
            from fastmcp.server.providers.skills import SkillsDirectoryProvider
            return SkillsDirectoryProvider(roots=self.skills_dir)
        except ImportError:
            print("⚠ FastMCP v3 SkillsProvider not available. Upgrade to FastMCP 3.0b1+")
            return None

    def get_skill(self, skill_id: str) -> Optional[Skill]:
        """Retrieve full skill instructions"""
        return self._skills.get(skill_id)
    
    def list_skills(self, category: Optional[str] = None) -> List[Dict]:
        """Return lightweight skill catalog"""
        skills = self._skills.values()
        if category:
            skills = [s for s in skills if s.category == category]
        
        return [{
            'skill_id': s.skill_id,
            'name': s.name,
            'description': s.description,
            'category': s.category,
            'context_tokens': s.context_tokens
        } for s in skills]
    
    def get_categories(self) -> List[str]:
        """Get all skill categories"""
        return list(set(skill.category for skill in self._skills.values()))
    
    def get_skills_by_category(self, category: str) -> List[Dict]:
        """Get lightweight catalog for specific category"""
        return self.list_skills(category=category)

