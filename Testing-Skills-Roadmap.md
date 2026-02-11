# Testing Skills Roadmap 🧪
**Complete Testing Mastery for Laravel & Full-Stack Development**

---

## 📊 Testing Types Overview

| Testing Type | Scope | Tools | Difficulty | Time to Learn |
|-------------|-------|-------|------------|---------------|
| Unit Testing | Single functions/methods | Pest, PHPUnit | ⭐ Beginner | 1-2 weeks |
| Integration Testing | Component interactions | Pest, SQLite | ⭐⭐ Intermediate | 2-3 weeks |
| Functional Testing | Complete features | Pest, PostgreSQL | ⭐⭐ Intermediate | 2-3 weeks |
| E2E Testing | Full user journeys | Playwright, Dusk | ⭐⭐⭐ Advanced | 3-4 weeks |
| API Testing | REST/GraphQL endpoints | Fetch, Postman | ⭐⭐ Intermediate | 2 weeks |
| Performance Testing | Load & stress | JMeter, K6 | ⭐⭐⭐ Advanced | 4 weeks |
| Security Testing | Vulnerabilities | OWASP ZAP | ⭐⭐⭐⭐ Expert | 6+ weeks |
| Regression Testing | Prevent breakage | Git, CI/CD | ⭐⭐ Intermediate | 2 weeks |
| Smoke Testing | Quick validation | Scripts | ⭐ Beginner | 1 week |
| Acceptance Testing | Business requirements | BDD, Behat | ⭐⭐⭐ Advanced | 3-4 weeks |
| Mutation Testing | Test quality | Infection | ⭐⭐⭐ Advanced | 3 weeks |
| Contract Testing | API contracts | Pact, OpenAPI | ⭐⭐⭐ Advanced | 3 weeks |

---

## 🎓 12 Testing Types - Deep Dive

### 1️⃣ Unit Testing

**What It Is:**
Testing individual units of code (functions, methods, classes) in complete isolation from dependencies.

**Why It Matters:**
- Fastest tests to run
- Easiest to debug
- Foundation of test pyramid
- Enables TDD workflow

**Laravel/PHP Tools:**
- **Pest PHP** (Modern, elegant syntax)
- **PHPUnit** (Traditional, powerful)
- **Mockery** (Mocking framework)

**Key Concepts:**
```php
// Example Pest unit test
it('calculates discount correctly', function () {
    $calculator = new DiscountCalculator();
    
    $result = $calculator->calculate(100, 0.15);
    
    expect($result)->toBe(85.0);
});

// Mocking dependencies
it('sends welcome email to new user', function () {
    Mail::fake();
    
    $service = new UserService();
    $service->createUser(['email' => 'test@example.com']);
    
    Mail::assertSent(WelcomeEmail::class);
});
```

**Learning Path:**
1. Week 1: Basic assertions and test structure
2. Week 2: Mocking and stubbing
3. Practice: Write 50+ unit tests

**Resources:**
- Pest PHP Documentation
- Laravel Testing Guide
- Test-Driven Laravel course

---

### 2️⃣ Integration Testing

**What It Is:**
Testing how multiple components work together (services, databases, APIs).

**Why It Matters:**
- Catches interface issues
- Validates data flow
- Tests real database interactions
- More realistic than unit tests

**Laravel Focus:**
- Repository pattern testing
- Service layer integration
- Database transactions
- Queue/job testing

**Key Concepts:**
```php
// Testing database integration
it('creates order with line items', function () {
    $order = Order::factory()->create();
    
    $order->lineItems()->createMany([
        ['product_id' => 1, 'quantity' => 2],
        ['product_id' => 2, 'quantity' => 1],
    ]);
    
    expect($order->lineItems)->toHaveCount(2);
    expect($order->total())->toBe(150.00);
});

// Testing external API integration
it('fetches shipping rates from carrier API', function () {
    Http::fake([
        'shipping-api.com/*' => Http::response(['rate' => 5.99])
    ]);
    
    $service = new ShippingService();
    $rate = $service->getRate($address);
    
    expect($rate)->toBe(5.99);
});
```

**Learning Path:**
1. Week 1: Database testing with factories
2. Week 2: Testing API integrations
3. Week 3: Queue and event testing

---

### 3️⃣ Functional Testing

**What It Is:**
Testing complete features from end to end within the application (without browser).

**Why It Matters:**
- Tests business logic
- Validates complete workflows
- No UI needed
- Fast execution

**Laravel Feature Tests:**
```php
// Complete user registration flow
it('registers new user and sends email', function () {
    Mail::fake();
    
    $response = $this->post('/register', [
        'name' => 'John Doe',
        'email' => 'john@example.com',
        'password' => 'password123',
    ]);
    
    $response->assertRedirect('/dashboard');
    $this->assertDatabaseHas('users', ['email' => 'john@example.com']);
    Mail::assertSent(WelcomeEmail::class);
});

// E-commerce checkout flow
it('completes checkout process', function () {
    $user = User::factory()->create();
    $product = Product::factory()->create(['price' => 50]);
    
    $this->actingAs($user)
        ->post('/cart/add', ['product_id' => $product->id])
        ->assertRedirect('/cart');
        
    $this->post('/checkout', [
        'payment_method' => 'card',
        'card_token' => 'tok_visa',
    ])->assertRedirect('/orders/success');
    
    expect($user->orders)->toHaveCount(1);
});
```

**Learning Path:**
1. Week 1: HTTP testing basics
2. Week 2: Authentication flows
3. Week 3: Complex multi-step features

---

### 4️⃣ E2E Testing (Browser)

**What It Is:**
Testing complete user journeys in a real browser, simulating actual user interactions.

**Why It Matters:**
- Tests JavaScript interactions
- Validates UI/UX
- Catches visual bugs
- Most realistic testing

**Tools:**
- **Playwright** (Modern, fast, powerful)
- **Laravel Dusk** (Laravel-native)
- **Cypress** (Developer-friendly)

**Key Concepts:**
```javascript
// Playwright E2E test
test('user can login and view dashboard', async ({ page }) => {
    await page.goto('http://localhost:8000');
    await page.fill('#email', 'user@example.com');
    await page.fill('#password', 'password');
    await page.click('button[type="submit"]');
    
    await expect(page).toHaveURL(/dashboard/);
    await expect(page.locator('h1')).toContainText('Dashboard');
});

// Visual regression testing
test('homepage matches snapshot', async ({ page }) => {
    await page.goto('http://localhost:8000');
    await expect(page).toHaveScreenshot();
});
```

```php
// Laravel Dusk test
test('shopping cart workflow', function () {
    $this->browse(function (Browser $browser) {
        $browser->visit('/products')
            ->click('.product-card:first-child .add-to-cart')
            ->visit('/cart')
            ->assertSee('Shopping Cart')
            ->click('.checkout-button')
            ->type('email', 'test@example.com')
            ->press('Complete Purchase')
            ->assertPathIs('/order/confirmation');
    });
});
```

**Learning Path:**
1. Week 1: Basic navigation and assertions
2. Week 2: Form interactions and AJAX
3. Week 3: Complex workflows
4. Week 4: Visual regression testing

---

### 5️⃣ API Testing

**What It Is:**
Testing REST/GraphQL APIs for correct responses, status codes, and data structure.

**Why It Matters:**
- Validates API contracts
- Tests authentication
- Ensures data integrity
- Critical for SPAs and mobile apps

**Tools:**
- **Fetch MCP** (via Gemini CLI)
- **Postman** (Popular GUI tool)
- **Pest HTTP** (Laravel native)

**Key Concepts:**
```php
// Testing Laravel API endpoints
it('returns paginated users list', function () {
    User::factory()->count(25)->create();
    
    $response = $this->getJson('/api/users?per_page=10');
    
    $response->assertStatus(200)
        ->assertJsonStructure([
            'data' => [['id', 'name', 'email']],
            'meta' => ['total', 'per_page', 'current_page'],
            'links' => ['first', 'last', 'prev', 'next'],
        ])
        ->assertJsonCount(10, 'data');
});

// Testing API authentication
it('requires authentication for protected endpoint', function () {
    $response = $this->getJson('/api/profile');
    $response->assertStatus(401);
    
    $user = User::factory()->create();
    $response = $this->actingAs($user, 'sanctum')
        ->getJson('/api/profile');
        
    $response->assertStatus(200)
        ->assertJson(['email' => $user->email]);
});

// Testing API validation
it('validates required fields on user creation', function () {
    $response = $this->postJson('/api/users', []);
    
    $response->assertStatus(422)
        ->assertJsonValidationErrors(['name', 'email']);
});
```

**Learning Path:**
1. Week 1: GET/POST/PUT/DELETE basics
2. Week 2: Authentication and authorization
3. Practice: Test 20+ API endpoints

---

### 6️⃣ Performance Testing

**What It Is:**
Testing system behavior under load, stress, and spike conditions.

**Why It Matters:**
- Identifies bottlenecks
- Validates scalability
- Prevents production issues
- Ensures SLA compliance

**Types:**
1. **Load Testing** - Normal load
2. **Stress Testing** - Breaking point
3. **Spike Testing** - Sudden load increases
4. **Endurance Testing** - Sustained load

**Tools:**
- **Apache JMeter** (Industry standard)
- **K6** (Modern, scriptable)
- **Locust** (Python-based)

**Key Concepts:**
```javascript
// K6 load test script
import http from 'k6/http';
import { check, sleep } from 'k6';

export let options = {
    stages: [
        { duration: '2m', target: 100 },  // Ramp up
        { duration: '5m', target: 100 },  // Stay
        { duration: '2m', target: 0 },    // Ramp down
    ],
};

export default function () {
    let response = http.get('http://localhost:8000/api/products');
    
    check(response, {
        'status is 200': (r) => r.status === 200,
        'response time < 200ms': (r) => r.timings.duration < 200,
    });
    
    sleep(1);
}
```

**Laravel Optimization Testing:**
```php
// Testing query performance
it('loads products efficiently', function () {
    Product::factory()->count(1000)->create();
    
    DB::enableQueryLog();
    
    $products = Product::with('category', 'tags')->paginate(20);
    
    $queries = DB::getQueryLog();
    expect(count($queries))->toBeLessThan(5); // N+1 prevention
});
```

**Learning Path:**
1. Week 1: JMeter basics
2. Week 2: Scripting load tests
3. Week 3: Analyzing results
4. Week 4: Database optimization

---

### 7️⃣ Security Testing

**What It Is:**
Testing for security vulnerabilities and ensuring proper protection mechanisms.

**Why It Matters:**
- Protects user data
- Prevents breaches
- Ensures compliance
- Maintains reputation

**OWASP Top 10 (2024):**
1. Broken Access Control
2. Cryptographic Failures
3. Injection (SQL, XSS, etc.)
4. Insecure Design
5. Security Misconfiguration
6. Vulnerable Components
7. Authentication Failures
8. Software Integrity Failures
9. Logging/Monitoring Failures
10. SSRF (Server-Side Request Forgery)

**Testing Approach:**
```php
// Testing SQL injection prevention
it('prevents SQL injection attacks', function () {
    $response = $this->get("/users?search=' OR '1'='1");
    $response->assertStatus(200);
    expect(User::count())->toBeGreaterThan(0); // Should not dump all users
});

// Testing XSS prevention
it('sanitizes user input to prevent XSS', function () {
    $response = $this->post('/comments', [
        'content' => '<script>alert("XSS")</script>',
    ]);
    
    $this->assertDatabaseHas('comments', [
        'content' => '&lt;script&gt;alert("XSS")&lt;/script&gt;',
    ]);
});

// Testing CSRF protection
it('requires CSRF token for state-changing requests', function () {
    $response = $this->post('/profile/update', [
        'name' => 'Hacker',
    ]);
    
    $response->assertStatus(419); // CSRF token mismatch
});

// Testing authentication brute force protection
it('rate limits login attempts', function () {
    for ($i = 0; $i < 6; $i++) {
        $this->post('/login', [
            'email' => 'test@example.com',
            'password' => 'wrong',
        ]);
    }
    
    $response = $this->post('/login', [
        'email' => 'test@example.com',
        'password' => 'correct',
    ]);
    
    $response->assertStatus(429); // Too many requests
});
```

**Learning Path:**
1. Weeks 1-2: OWASP Top 10 fundamentals
2. Weeks 3-4: Penetration testing basics
3. Weeks 5-6: Laravel security best practices

---

### 8️⃣ Regression Testing

**What It Is:**
Re-running existing tests to ensure new changes haven't broken existing functionality.

**Why It Matters:**
- Prevents feature breakage
- Enables confident refactoring
- Supports continuous delivery
- Maintains code quality

**Automation Strategies:**
```yaml
# GitHub Actions workflow
name: Test Suite

on: [push, pull_request]

jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v2
      - name: Setup PHP
        uses: shivammathur/setup-php@v2
        with:
          php-version: '8.3'
      - name: Install dependencies
        run: composer install
      - name: Run tests
        run: ./vendor/bin/pest --coverage
      - name: Upload coverage
        uses: codecov/codecov-action@v2
```

**Git Hooks:**
```bash
# .git/hooks/pre-commit
#!/bin/sh
./vendor/bin/pest --stop-on-failure
if [ $? -ne 0 ]; then
    echo "Tests failed. Commit aborted."
    exit 1
fi
```

**Learning Path:**
1. Week 1: CI/CD basics
2. Week 2: Git hooks and automation

---

### 9️⃣ Smoke Testing

**What It Is:**
Quick, basic tests to verify critical functionality after deployment.

**Why It Matters:**
- Fast feedback
- Catches major issues
- Pre-deployment validation
- Production monitoring

**Example Suite:**
```php
// Smoke tests
describe('Critical paths', function () {
    it('homepage loads', function () {
        $this->get('/')->assertStatus(200);
    });
    
    it('database connection works', function () {
        expect(DB::connection()->getPdo())->not->toBeNull();
    });
    
    it('cache is accessible', function () {
        Cache::put('test', 'value', 10);
        expect(Cache::get('test'))->toBe('value');
    });
    
    it('queue connection works', function () {
        dispatch(new TestJob());
        // Should not throw exception
    });
});
```

**Learning Path:**
- Week 1: Identify critical paths and implement

---

### 🔟 Acceptance Testing (BDD)

**What It Is:**
Testing against business requirements using natural language (Given/When/Then).

**Why It Matters:**
- Aligns with business requirements
- Improves communication
- Living documentation
- Stakeholder involvement

**Behat/BDD Example:**
```gherkin
Feature: User Registration
  As a visitor
  I want to register for an account
  So that I can access member features

  Scenario: Successful registration
    Given I am on the registration page
    When I fill in "name" with "John Doe"
    And I fill in "email" with "john@example.com"
    And I fill in "password" with "SecurePass123"
    And I press "Register"
    Then I should see "Welcome, John!"
    And I should receive a welcome email
```

**Pest BDD Style:**
```php
test('user can register successfully')
    ->given(fn() => $this->visit('/register'))
    ->when(fn() => $this->fillForm([
        'name' => 'John Doe',
        'email' => 'john@example.com',
        'password' => 'SecurePass123',
    ]))
    ->when(fn() => $this->press('Register'))
    ->then(fn() => $this->assertSee('Welcome, John!'))
    ->then(fn() => Mail::assertSent(WelcomeEmail::class));
```

**Learning Path:**
1. Week 1: BDD concepts and Gherkin
2. Week 2-3: Writing scenarios
3. Week 4: Stakeholder collaboration

---

### 1️⃣1️⃣ Mutation Testing

**What It Is:**
Testing your tests by introducing bugs (mutations) and verifying tests catch them.

**Why It Matters:**
- Measures test quality
- Identifies weak tests
- Improves assertions
- Goes beyond coverage

**Using Infection PHP:**
```bash
# Install
composer require --dev infection/infection

# Configure
infection --configure

# Run
./vendor/bin/infection
```

**Example:**
```php
// Original code
public function calculateDiscount(int $price): int
{
    return $price - ($price * 0.10);
}

// Mutation: Changed 0.10 to 0.11
// If your test still passes, it's weak!

// Strong test
it('calculates 10% discount correctly', function () {
    $result = calculateDiscount(100);
    expect($result)->toBe(90); // Will catch the mutation
});
```

**Mutation Score:**
- < 50%: Poor test quality
- 50-70%: Acceptable
- 70-85%: Good
- > 85%: Excellent

**Learning Path:**
1. Week 1: Understand mutations
2. Week 2: Analyze results
3. Week 3: Improve test quality

---

### 1️⃣2️⃣ Contract Testing

**What It Is:**
Testing API contracts between services to ensure compatibility.

**Why It Matters:**
- Prevents breaking changes
- Enables independent deployment
- Documents API expectations
- Microservices essential

**Consumer-Driven Contracts:**
```php
// Define contract
$contract = [
    'request' => [
        'method' => 'GET',
        'path' => '/api/users/123',
    ],
    'response' => [
        'status' => 200,
        'body' => [
            'id' => 123,
            'name' => 'string',
            'email' => 'string',
        ],
    ],
];

// Test contract
it('matches user API contract', function () use ($contract) {
    $response = $this->getJson($contract['request']['path']);
    
    $response->assertStatus($contract['response']['status'])
        ->assertJsonStructure($contract['response']['body']);
});
```

**OpenAPI/Swagger:**
```yaml
openapi: 3.0.0
paths:
  /api/users/{id}:
    get:
      responses:
        '200':
          content:
            application/json:
              schema:
                type: object
                properties:
                  id: { type: integer }
                  name: { type: string }
                  email: { type: string }
```

**Learning Path:**
1. Week 1: OpenAPI specification
2. Week 2: Consumer contracts
3. Week 3: Testing strategies

---

## 🎯 Complete Testing Roadmap (6 Months)

### Month 1: Foundations
- **Weeks 1-2:** Unit Testing with Pest
- **Weeks 3-4:** Integration Testing

**Goal:** Write 100+ unit tests

### Month 2: Feature & API Testing
- **Weeks 1-2:** Functional/Feature Testing
- **Weeks 3-4:** API Testing

**Goal:** Test 20+ API endpoints and features

### Month 3: UI & E2E
- **Weeks 1-2:** Playwright basics
- **Weeks 3-4:** Laravel Dusk and complex flows

**Goal:** Automate 10+ user journeys

### Month 4: Advanced Testing
- **Weeks 1-2:** Security Testing (OWASP Top 10)
- **Weeks 3-4:** Performance Testing

**Goal:** Security audit and load testing

### Month 5: Quality & Automation
- **Weeks 1-2:** Mutation Testing
- **Weeks 3-4:** CI/CD and Regression

**Goal:** 80%+ mutation score, automated pipeline

### Month 6: Mastery
- **Weeks 1-2:** Acceptance Testing (BDD)
- **Weeks 3-4:** Contract Testing

**Goal:** Complete testing portfolio

---

## 📚 Recommended Resources

### Books
- "Test Driven Development" by Kent Beck
- "Growing Object-Oriented Software, Guided by Tests"
- "The Art of Unit Testing"

### Courses
- Test-Driven Laravel (course by Adam Wathan)
- Pest PHP Masterclass
- Playwright Testing Academy

### Tools to Master
1. Pest PHP
2. Playwright
3. Postman/Insomnia
4. JMeter/K6
5. OWASP ZAP

---

**Your journey to testing mastery starts now!** 🚀
