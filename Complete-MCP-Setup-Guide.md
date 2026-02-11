# Complete MCP Server Setup Guide
**For Development, Testing, Design & Laravel**

## 📊 Installation Summary
✅ **13 MCP Servers Installed & Enabled**

---

## 🎯 MCP Servers by Category

### 📚 Development & Documentation (3 servers)

#### 1. **Context7** ✅ Connected
- **Purpose**: Up-to-date library documentation for 1000+ libraries
- **Best For**: Laravel, React, Next.js, Vue, PHP packages
- **Usage**: "use context7 to show me Laravel 11 validation rules"
- **No Setup Required**

#### 2. **Filesystem** ✅ Connected
- **Purpose**: File and directory operations
- **Best For**: Reading, writing, editing files
- **Usage**: "Create a new Laravel controller"
- **No Setup Required**

#### 3. **Memory** ✅ Connected
- **Purpose**: Persistent knowledge storage across sessions
- **Best For**: Remembering project context and preferences
- **Usage**: Automatic - remembers your coding patterns
- **No Setup Required**

---

### 🔄 Version Control & GitHub (2 servers)

#### 4. **Git** ⚙️ Enabled
- **Purpose**: Git version control operations
- **Best For**: Commits, branches, diffs, history
- **Usage**: "Commit these changes with a descriptive message"
- **Laravel**: Perfect for tracking migrations and model changes

#### 5. **GitHub** ✅ Connected
- **Purpose**: GitHub API integration
- **Best For**: Issues, PRs, repo management
- **Usage**: "Create an issue for this Laravel bug"
- **Setup**: `export GITHUB_TOKEN="your_token_here"`

---

### 🗄️ Database Operations (2 servers)

#### 6. **PostgreSQL** ⚙️ Enabled
- **Purpose**: PostgreSQL database management
- **Best For**: Laravel database queries, migrations
- **Usage**: "Show me all tables in my Laravel database"
- **Setup**: `export POSTGRES_CONNECTION_STRING="postgresql://user:pass@localhost:5432/dbname"`

#### 7. **SQLite** ⚙️ Enabled
- **Purpose**: SQLite database operations
- **Best For**: Local Laravel development, testing
- **Usage**: "Query the users table in my test database"
- **Perfect for Laravel testing with in-memory databases**

---

### 🌐 Web, API & Testing (4 servers)

#### 8. **Fetch** ⚙️ Enabled
- **Purpose**: HTTP requests and API testing
- **Best For**: Testing Laravel APIs, external integrations
- **Usage**: "Test my Laravel API endpoint at /api/users"
- **Great for**: Testing RESTful APIs built with Laravel

#### 9. **Playwright** ⚙️ Enabled
- **Purpose**: Browser automation and E2E testing
- **Best For**: Laravel Dusk-style testing, UI automation
- **Usage**: "Test the login flow in my Laravel app"
- **E2E Testing**: Perfect for testing Laravel Blade views

#### 10. **Puppeteer** ⚙️ Enabled
- **Purpose**: Chrome/Chromium browser control
- **Best For**: PDF generation, screenshots, Laravel testing
- **Usage**: "Generate a PDF of my Laravel invoice view"
- **Laravel Use**: Test email templates, generate reports

#### 11. **Brave Search** ⚙️ Enabled
- **Purpose**: Web search integration
- **Best For**: Finding Laravel packages, documentation
- **Usage**: "Search for Laravel packages for PDF generation"
- **Setup**: May require API key for higher limits

---

### 🐳 DevOps & Containers (1 server)

#### 12. **Docker** ⚙️ Enabled
- **Purpose**: Docker container management
- **Best For**: Laravel Sail, container orchestration
- **Usage**: "Show me my Laravel Sail containers"
- **Perfect for**: Managing Laravel development environment

---

### 🧠 AI Enhancement (1 server)

#### 13. **Sequential Thinking** ⚙️ Enabled
- **Purpose**: Enhanced reasoning for complex problems
- **Best For**: Laravel architecture decisions, debugging
- **Usage**: Automatic - improves complex problem-solving
- **Great for**: Designing Laravel applications

---

## 🚀 Laravel-Specific Use Cases

### Laravel Development Workflow
```
1. "use context7 to show me Laravel 11 Eloquent relationships"
2. "Create a new Laravel model with migration"
3. "Write a controller with CRUD operations"
4. "Test this API endpoint with Fetch"
5. "Commit changes with message 'Add user management'"
6. "Create GitHub issue for additional features"
```

### Laravel Testing Workflow (Pest/PHPUnit)
```
1. "Analyze my Laravel test structure"
2. "Generate unit tests for UserService using Pest"
3. "Create feature tests for authentication"
4. "Run tests against SQLite test database"
5. "Use Playwright to test the checkout flow"
```

### Laravel API Development
```
1. "use context7 to show me Laravel API resources"
2. "Create RESTful API for products"
3. "Test POST /api/products with Fetch"
4. "Generate API documentation"
5. "Test rate limiting with multiple requests"
```

### Laravel + Docker Workflow
```
1. "Show my Laravel Sail containers"
2. "Check database container logs"
3. "Restart the Redis container"
4. "Connect to PostgreSQL in Docker"
```

---

## 📝 Laravel MCP Integration

### Official Laravel MCP Package
Laravel has official MCP support! You can build MCP servers IN your Laravel app:

```bash
# Install Laravel MCP
composer require laravel/mcp

# Publish configuration
php artisan vendor:publish --provider="Laravel\Mcp\McpServiceProvider"

# Create MCP server
php artisan make:mcp-server TaskServer

# Create MCP tools
php artisan make:mcp-tool CreateTaskTool
```

### Example: Laravel MCP Server
```php
// app/Mcp/Servers/AppServer.php
use Laravel\Mcp\Server;

class AppServer extends Server
{
    protected string $name = 'My Laravel App';
    protected array $tools = [
        \App\Mcp\Tools\CreateUser::class,
        \App\Mcp\Tools\SearchProducts::class,
    ];
}

// routes/ai.php
use Laravel\Mcp\Facades\Mcp;

Mcp::web('/mcp/app', AppServer::class)
    ->middleware('auth:sanctum');
```

---

## 🧪 Testing Tools for Laravel

### Recommended Testing Setup

1. **Pest PHP** (Laravel's preferred testing framework)
```bash
composer require pestphp/pest --dev
composer require pestphp/pest-plugin-laravel --dev
php artisan pest:install
```

2. **MCP-Jest** (For testing MCP servers)
```bash
npm install mcp-jest --save-dev
```

3. **Laravel Testing with MCP**
```php
// tests/Feature/UserTest.php
it('creates a new user', function () {
    $response = $this->postJson('/api/users', [
        'name' => 'John Doe',
        'email' => 'john@example.com',
    ]);
    
    $response->assertStatus(201);
});
```

---

## 🔐 Required Environment Setup

### GitHub Integration
```bash
# Add to ~/.zshrc
export GITHUB_TOKEN="ghp_your_token_here"

# Reload
source ~/.zshrc
```

### PostgreSQL (for Laravel)
```bash
# Laravel .env
DB_CONNECTION=pgsql
DB_HOST=127.0.0.1
DB_PORT=5432
DB_DATABASE=laravel
DB_USERNAME=postgres
DB_PASSWORD=password

# MCP Server
export POSTGRES_CONNECTION_STRING="postgresql://postgres:password@localhost:5432/laravel"
```

### Brave Search (Optional)
```bash
export BRAVE_API_KEY="your_brave_api_key"
```

---

## 💡 Pro Tips for Laravel Development

### 1. Context7 for Laravel Packages
```
"use context7 to show me Spatie Laravel Permission package"
"use context7 /laravel/framework to explain service providers"
```

### 2. Database Operations
```
"Connect to my Laravel PostgreSQL database"
"Show me all migrations that haven't been run"
"Query users where created_at is today"
```

### 3. Testing Automation
```
"Generate Pest tests for my UserController"
"Use Playwright to test my Laravel login form"
"Test this API endpoint and validate the JSON response"
```

### 4. Docker + Laravel Sail
```
"List all Laravel Sail containers"
"Show logs for the mysql container"
"Execute 'php artisan migrate' in the Laravel container"
```

### 5. Version Control
```
"Show me uncommitted changes in my Laravel app"
"Create a feature branch for user-authentication"
"Commit with message 'Add user authentication with Sanctum'"
```

---

## 📋 Quick Commands Reference

### Gemini CLI
```bash
gemini                          # Start Gemini CLI
gemini mcp list                 # List all MCP servers
gemini mcp enable <name>        # Enable server
gemini mcp disable <name>       # Disable server
```

### Laravel Artisan + MCP
```bash
php artisan mcp:serve           # Start Laravel MCP server
php artisan make:mcp-server     # Create MCP server
php artisan make:mcp-tool       # Create MCP tool
php artisan mcp:inspector       # Test MCP server
```

### Testing
```bash
php artisan test                # Run Laravel tests
./vendor/bin/pest               # Run Pest tests
./vendor/bin/pest --parallel    # Parallel testing
npm run test                    # Run JavaScript tests
```

---

## 🎯 Skill-Based Learning Paths

### 🎓 Skill Development - Comprehensive Testing Mastery

#### 1. **Unit Testing** (Testing individual components in isolation)
**Tools:** Context7, Filesystem, Memory
**Frameworks:** Pest, PHPUnit, Jest
**Skills to Learn:**
- Writing isolated test cases
- Mocking dependencies and services
- Test-Driven Development (TDD)
- Code coverage analysis
- Assertion techniques

**Practice Path:**
```
1. "use context7 to show me Pest PHP unit testing examples"
2. "Create unit tests for my UserService class"
3. "Generate mocks for external API dependencies"
4. "Analyze test coverage for my Laravel models"
5. "Refactor code to make it more testable"
```

#### 2. **Integration Testing** (Testing component interactions)
**Tools:** PostgreSQL, SQLite, Fetch, Git
**Focus:** Database interactions, API integrations, Service communication
**Skills to Learn:**
- Database transaction testing
- API integration testing
- Service layer testing
- Repository pattern testing
- Testing middleware and pipelines

**Practice Path:**
```
1. "use context7 to show me Laravel integration testing patterns"
2. "Test database transactions in my OrderService"
3. "Create integration tests for payment gateway"
4. "Test email queue integration with Redis"
5. "Verify API authentication flow"
```

#### 3. **Functional Testing** (Testing complete features)
**Tools:** Fetch, PostgreSQL, Filesystem
**Focus:** Feature completeness, User workflows, Business logic
**Skills to Learn:**
- Feature testing in Laravel
- End-to-end feature flows
- Complex business logic validation
- Multi-step processes
- State management testing

**Practice Path:**
```
1. "use context7 for Laravel feature testing best practices"
2. "Create feature tests for user registration flow"
3. "Test complete checkout process with payment"
4. "Verify order fulfillment workflow"
5. "Test user authentication and authorization"
```

#### 4. **E2E Testing (Browser/UI)** (Testing full user journeys)
**Tools:** Playwright, Puppeteer, Fetch
**Frameworks:** Laravel Dusk, Playwright, Cypress
**Skills to Learn:**
- Browser automation
- UI interaction testing
- Cross-browser testing
- Visual regression testing
- Performance testing

**Practice Path:**
```
1. "use context7 to show me Playwright with Laravel"
2. "Use Playwright to test login and dashboard navigation"
3. "Create E2E tests for shopping cart checkout"
4. "Test form validation and error messages"
5. "Generate screenshots for different viewport sizes"
```

#### 5. **API Testing** (Testing REST/GraphQL APIs)
**Tools:** Fetch, Context7, GitHub
**Focus:** HTTP requests, Response validation, Status codes
**Skills to Learn:**
- RESTful API testing
- GraphQL query testing
- Request/response validation
- Authentication testing
- Rate limiting testing

**Practice Path:**
```
1. "use context7 for API testing strategies"
2. "Test GET /api/users endpoint with different parameters"
3. "Verify POST request validation and error responses"
4. "Test API authentication with Bearer tokens"
5. "Check rate limiting on public endpoints"
```

#### 6. **Performance Testing** (Testing speed and scalability)
**Tools:** Fetch, Docker, PostgreSQL, Memory
**Focus:** Load testing, Stress testing, Benchmark analysis
**Skills to Learn:**
- Load testing with Apache JMeter
- Stress testing endpoints
- Database query optimization
- Cache performance testing
- Concurrent user simulation

**Practice Path:**
```
1. "use context7 for Laravel performance testing tools"
2. "Benchmark API response times under load"
3. "Test database query performance with large datasets"
4. "Analyze Redis cache hit rates"
5. "Simulate 1000 concurrent users on checkout"
```

#### 7. **Security Testing** (Testing vulnerabilities)
**Tools:** Fetch, Brave Search, Context7
**Focus:** SQL injection, XSS, CSRF, Authentication bypasses
**Skills to Learn:**
- OWASP Top 10 vulnerabilities
- Penetration testing basics
- Security headers validation
- Input sanitization testing
- Authentication security

**Practice Path:**
```
1. "use context7 for Laravel security testing"
2. "Test for SQL injection vulnerabilities"
3. "Verify CSRF token protection on forms"
4. "Test XSS prevention in user inputs"
5. "Validate authentication and session security"
```

#### 8. **Regression Testing** (Ensuring old features still work)
**Tools:** Git, GitHub, Memory, Filesystem
**Focus:** Preventing feature breakage, Continuous testing
**Skills to Learn:**
- Automated regression suites
- Git hook integration
- CI/CD pipeline testing
- Test automation strategies
- Version comparison testing

**Practice Path:**
```
1. "Compare current branch tests with main branch"
2. "Run full test suite on every commit"
3. "Identify tests broken by recent changes"
4. "Create regression test suite for critical features"
5. "Set up GitHub Actions for automated testing"
```

#### 9. **Smoke Testing** (Quick sanity checks)
**Tools:** Fetch, Docker, Playwright
**Focus:** Critical path verification, Quick validation
**Skills to Learn:**
- Critical feature identification
- Quick validation scripts
- Health check endpoints
- Deployment verification
- Essential functionality checks

**Practice Path:**
```
1. "Create smoke tests for critical user journeys"
2. "Test homepage loads and displays correctly"
3. "Verify database connection is working"
4. "Check authentication system is operational"
5. "Confirm payment gateway is reachable"
```

#### 10. **Acceptance Testing** (Validating business requirements)
**Tools:** Context7, Playwright, Filesystem
**Focus:** User story validation, Business requirements
**Skills to Learn:**
- Behavior-Driven Development (BDD)
- Gherkin syntax (Given/When/Then)
- Stakeholder collaboration
- Acceptance criteria validation
- User story testing

**Practice Path:**
```
1. "use context7 for BDD and acceptance testing"
2. "Write acceptance tests for user registration story"
3. "Create Given/When/Then scenarios for checkout"
4. "Validate business rules in payment processing"
5. "Test user permissions match requirements"
```

#### 11. **Mutation Testing** (Testing your tests)
**Tools:** Context7, Memory, Filesystem
**Focus:** Test quality, Coverage effectiveness
**Skills to Learn:**
- Mutation testing concepts
- Test suite quality analysis
- Identifying weak tests
- Improving test assertions
- Coverage vs quality

**Practice Path:**
```
1. "use context7 for PHP mutation testing with Infection"
2. "Run mutation testing on UserController tests"
3. "Identify surviving mutants in test suite"
4. "Improve test assertions to catch mutations"
5. "Achieve 80%+ mutation score"
```

#### 12. **Contract Testing** (Testing API contracts)
**Tools:** Fetch, Context7, GitHub
**Focus:** API contracts, Microservices testing
**Skills to Learn:**
- Consumer-driven contracts
- API schema validation
- OpenAPI/Swagger testing
- Microservice compatibility
- Breaking change detection

**Practice Path:**
```
1. "use context7 for API contract testing"
2. "Define OpenAPI schema for my Laravel API"
3. "Validate responses match API contract"
4. "Test backward compatibility of API changes"
5. "Create consumer contract tests"
```

---

### 🏗️ Laravel-Specific Learning Paths

### Laravel Beginner Path
1. Use Context7 to learn Laravel fundamentals
2. Use Filesystem to explore Laravel structure
3. Use Git to track your learning projects
4. Use SQLite for simple testing
5. Practice unit testing with Pest

### Laravel API Development
1. Context7 for API best practices
2. Fetch for endpoint testing
3. PostgreSQL for production-like database
4. GitHub for API documentation
5. Contract testing for API stability

### Laravel Testing Expert
1. Context7 for Pest/PHPUnit docs
2. Unit testing with Pest
3. Integration testing with databases
4. Playwright for E2E browser testing
5. Fetch for API testing
6. Performance testing with load tools
7. Docker for isolated test environments

### Laravel DevOps
1. Docker for container management
2. Git for deployment workflows
3. GitHub for CI/CD integration
4. PostgreSQL for production databases
5. Automated regression testing
6. Smoke testing for deployments

---

## 🐛 Troubleshooting

### Server Won't Connect
```bash
# Restart Gemini CLI
# Check if npx is working
npx --version

# Reinstall specific server
gemini mcp remove <server-name>
gemini mcp add <server-name> npx --scope user -y <package>
```

### Laravel MCP Issues
```bash
# Clear Laravel caches
php artisan config:clear
php artisan cache:clear
php artisan route:clear

# Check MCP routes
php artisan route:list | grep mcp
```

### Database Connection Issues
```bash
# Test PostgreSQL connection
psql -h localhost -U postgres -d laravel

# Check Laravel database connection
php artisan db:show
```

---

## 📚 Additional Resources

### Official Documentation
- [Gemini CLI](https://github.com/google-gemini/gemini-cli)
- [Laravel MCP](https://laravel.com/docs/mcp)
- [Context7](https://context7.com)
- [Pest PHP](https://pestphp.com)

### Laravel Testing
- [Laravel Testing Docs](https://laravel.com/docs/testing)
- [Pest Laravel Plugin](https://pestphp.com/docs/plugins/laravel)
- [Laravel Dusk](https://laravel.com/docs/dusk)

### MCP Resources
- [MCP Specification](https://modelcontextprotocol.io)
- [MCP Servers Registry](https://github.com/modelcontextprotocol/servers)
- [PHP MCP Library](https://github.com/php-mcp/laravel)

---

## 📊 Status Overview

| Server | Status | Laravel Use | Testing Use |
|--------|--------|-------------|-------------|
| Context7 | ✅ | Documentation | Test examples |
| Filesystem | ✅ | File ops | Test file creation |
| Memory | ✅ | Context retention | Test history |
| Git | ⚙️ | Version control | Test commits |
| GitHub | ✅ | Issue tracking | CI/CD |
| PostgreSQL | ⚙️ | Database | Integration tests |
| SQLite | ⚙️ | Testing DB | Unit tests |
| Fetch | ⚙️ | API testing | HTTP tests |
| Playwright | ⚙️ | E2E testing | Browser tests |
| Puppeteer | ⚙️ | PDF generation | Screenshot tests |
| Docker | ⚙️ | Sail management | Test environment |
| Sequential Thinking | ⚙️ | Architecture | Complex debugging |
| Brave Search | ⚙️ | Package discovery | Solution research |

**Total:** 13 servers | **Connected:** 4 | **Enabled:** 13

---

**Last Updated**: 2026-02-07
**Your system is now fully equipped for Laravel development, testing, and design!** 🚀
