# MCP Servers - Quick Reference Card

## 🎯 Installed & Configured (10 Servers)

### 📚 Documentation & Development
- **Context7** - Up-to-date library documentation (1000+ libraries)

### 📁 File Operations  
- **Filesystem** - Read, write, search files and directories

### 🔄 Version Control
- **Git** - Git operations (commit, branch, diff)
- **GitHub** - GitHub API (issues, PRs, repos) *Requires: GITHUB_TOKEN*

### 🗄️ Databases
- **PostgreSQL** - PostgreSQL queries and management *Requires: Connection string*
- **SQLite** - SQLite database operations

### 🌐 Web & Testing
- **Fetch** - HTTP requests and API testing
- **Playwright** - Browser automation and E2E testing
- **Puppeteer** - Chrome/Chromium browser control

### 🐳 DevOps
- **Docker** - Container management and operations

---

## ⚡ Quick Commands

```bash
# Start Gemini CLI
gemini

# View all servers
gemini mcp list

# Enable/Disable
gemini mcp enable <name>
gemini mcp disable <name>
```

---

## 💡 Common Usage Patterns

**Development:**
- "use context7 to show me Next.js 15 app router"
- "Create a new component file"
- "Commit with message 'Add feature'"

**Testing:**
- "Test the API at http://localhost:3000/api"
- "Use playwright to test the login page"

**Database:**
- "Query users table in PostgreSQL"
- "Show all tables in SQLite database"

**DevOps:**
- "List running Docker containers"
- "Show container logs"

---

## 📍 Documentation Locations
- **Full Guide**: `~/.gemini-mcp-servers.md`
- **Best Practices**: `~/.gemini-best-practices.md`
- **Settings**: `~/.gemini/settings.json`

---

## 🔐 Required Setup

**GitHub:**
```bash
export GITHUB_TOKEN="your_token"
```

**PostgreSQL:**
```bash
export POSTGRES_CONNECTION_STRING="postgresql://user:pass@host:5432/db"
```

---

**Status**: ✅ All 10 servers installed and enabled
**Last Updated**: 2026-02-07
