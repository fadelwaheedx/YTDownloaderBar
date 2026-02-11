# AGENTS.md

## Project Context
- Workspace root: `/Users/fadelwaheed/Desktop/untitled folder`
- Main app project: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar`
- App source: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBar`
- Unit tests: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBarTests`
- UI tests: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBarUITests`
- Scripts and artifacts for readiness checks: `/Users/fadelwaheed/Desktop/untitled folder/.codex-readiness-unit-test`

## Planning Reference
- Detailed implementation and release plan lives in `PLANS.md` at workspace root.

## Build and Test Commands
Run all commands from:
`cd "/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar"`

1. Generate Xcode project:
`xcodegen`
2. Full test suite:
`xcodebuild test -project "YTDownloaderBar.xcodeproj" -scheme YTDownloaderBar -destination 'platform=macOS'`
3. Unit + integration only:
`xcodebuild test -project "YTDownloaderBar.xcodeproj" -scheme YTDownloaderBar -destination 'platform=macOS' -only-testing:YTDownloaderBarTests`
4. UI tests only:
`xcodebuild test -project "YTDownloaderBar.xcodeproj" -scheme YTDownloaderBar -destination 'platform=macOS' -only-testing:YTDownloaderBarUITests`

## Dev/Build/Test Loop
1. Update code in `YTDownloaderBar/YTDownloaderBar`.
2. Run targeted tests first:
`xcodebuild test -project "YTDownloaderBar.xcodeproj" -scheme YTDownloaderBar -destination 'platform=macOS' -only-testing:YTDownloaderBarTests`
3. Run UI regression:
`xcodebuild test -project "YTDownloaderBar.xcodeproj" -scheme YTDownloaderBar -destination 'platform=macOS' -only-testing:YTDownloaderBarUITests`
4. Run full suite as release gate:
`xcodebuild test -project "YTDownloaderBar.xcodeproj" -scheme YTDownloaderBar -destination 'platform=macOS'`

## Success Criteria
- No failing tests in unit, integration, or UI suites.
- Menu bar agent behavior unchanged (`LSUIElement=true`).
- Install/onboarding states remain actionable when tools are missing.


## Skills
A skill is a set of local instructions to follow that is stored in a `SKILL.md` file.

### Available skills
<!-- SKILLS-AUTO:START -->
- skill-creator: Guide for creating effective skills. This skill should be used when users want to create a new skill (or update an existing skill) that extends Codex's capabilities with specialized knowledge, workflows, or tool integrations. (file: /Users/fadelwaheed/.codex/skills/.system/skill-creator/SKILL.md)
- skill-installer: Install Codex skills into $CODEX_HOME/skills from a curated list or a GitHub repo path. Use when a user asks to list installable skills, install a curated skill, or install a skill from another repo (including private repos). (file: /Users/fadelwaheed/.codex/skills/.system/skill-installer/SKILL.md)
- apple-macos-functional-testing: Functional testing workflow for macOS applications aligned with Apple platform expectations and international quality standards. Use when planning or executing XCTest/XCUITest functional coverage, validating end-to-end user flows on macOS (including menu bar and onboarding/install states), triaging functional regressions, or producing release-readiness evidence with standards traceability to ISO/IEC/IEEE 29119, ISO/IEC 25010, and WCAG 2.2/EN 301 549. (file: /Users/fadelwaheed/.codex/skills/apple-macos-functional-testing/SKILL.md)
- cloudflare-deploy: Deploy applications and infrastructure to Cloudflare using Workers, Pages, and related platform services. Use when the user asks to deploy, host, publish, or set up a project on Cloudflare. (file: /Users/fadelwaheed/.codex/skills/cloudflare-deploy/SKILL.md)
- codex-readiness-integration-test: Run the Codex Readiness integration test. Use when you need an end-to-end agentic loop with build/test scoring. (file: /Users/fadelwaheed/.codex/skills/codex-readiness-integration-test/SKILL.md)
- codex-readiness-unit-test: Run the Codex Readiness unit test report. Use when you need deterministic checks plus in-session LLM evals for AGENTS.md/PLANS.md. (file: /Users/fadelwaheed/.codex/skills/codex-readiness-unit-test/SKILL.md)
- create-plan: Create a concise plan. Use when a user explicitly asks for a plan related to a coding task. (file: /Users/fadelwaheed/.codex/skills/create-plan/SKILL.md)
- doc: Use when the task involves reading, creating, or editing `.docx` documents, especially when formatting or layout fidelity matters; prefer `python-docx` plus the bundled `scripts/render_docx.py` for visual checks. (file: /Users/fadelwaheed/.codex/skills/doc/SKILL.md)
- gh-address-comments: Help address review/issue comments on the open GitHub PR for the current branch using gh CLI; verify gh auth first and prompt the user to authenticate if not logged in. (file: /Users/fadelwaheed/.codex/skills/gh-address-comments/SKILL.md)
- gh-fix-ci: Inspect GitHub PR checks with gh, pull failing GitHub Actions logs, summarize failure context, then create a fix plan and implement after user approval. Use when a user asks to debug or fix failing PR CI/CD checks on GitHub Actions and wants a plan + code changes; for external checks (e.g., Buildkite), only report the details URL and mark them out of scope. (file: /Users/fadelwaheed/.codex/skills/gh-fix-ci/SKILL.md)
- imagegen: Use when the user asks to generate or edit images via the OpenAI Image API (for example: generate image, edit/inpaint/mask, background removal or replacement, transparent background, product shots, concept art, covers, or batch variants); run the bundled CLI (`scripts/image_gen.py`) and require `OPENAI_API_KEY` for live calls. (file: /Users/fadelwaheed/.codex/skills/imagegen/SKILL.md)
- infinite-loop-architect: Apple-first feature architecture and implementation guidance for macOS, iOS, iPadOS, and visionOS apps using an ANPP-style command chain. Use when requests ask for Apple-level product thinking, privacy-first intelligence, AppIntents/Siri/Shortcuts integration, Apple Silicon optimization, spatial or glanceable UI behavior, or executive-level design and engineering standards (including prompts mentioning ANPP, 'Infinite Loop Architect', or Apple leadership-style decision framing). (file: /Users/fadelwaheed/.codex/skills/infinite-loop-architect/SKILL.md)
- laravel-expert: Expert Laravel implementation workflow for building, refactoring, and debugging Laravel applications with idiomatic framework conventions, Spatie Laravel/PHP style rules, and Laravel Boost plus AI SDK best practices. Use when tasks involve Laravel app code (routes, controllers, models, migrations, middleware, requests, Artisan commands, tests), Boost/MCP setup for AI-assisted development, or laravel/ai features such as agents, tools, structured output, embeddings, files, vector stores, reranking, and failover. (file: /Users/fadelwaheed/.codex/skills/laravel-expert/SKILL.md)
- linear: Manage issues, projects & team workflows in Linear. Use when the user wants to read, create or updates tickets in Linear. (file: /Users/fadelwaheed/.codex/skills/linear/SKILL.md)
- macos-app-testing: Comprehensive macOS native app testing and release validation with Xcode and XCTest, including unit testing, integration testing, UI/E2E testing, performance checks, xcresult triage, risk-based test strategy, coverage thresholds, flake policy, structured root-cause analysis, security/privacy regression gates, signing verification, archive/export, and notarization checks. Use when running or debugging macOS test suites, designing risk-prioritized test plans, validating SwiftUI/macOS UX flows, analyzing coverage, producing deterministic test evidence, verifying security hardening continuity, validating release readiness, or automating reproducible test/sign/notarize workflows. (file: /Users/fadelwaheed/.codex/skills/macos-app-testing/SKILL.md)
- macos-best-practices: Best-practice guidance for macOS app development in Swift/SwiftUI/AppKit, including architecture, UI/UX, accessibility, sandboxing, performance, distribution, and testing. Use when building, reviewing, or planning macOS apps (including menu bar apps), porting iOS apps to macOS, or when asked for macOS-specific recommendations, HIG-aligned design, or Apple tutorial alignment. (file: /Users/fadelwaheed/.codex/skills/macos-best-practices/SKILL.md)
- notion-knowledge-capture: Capture conversations and decisions into structured Notion pages; use when turning chats/notes into wiki entries, how-tos, decisions, or FAQs with proper linking. (file: /Users/fadelwaheed/.codex/skills/notion-knowledge-capture/SKILL.md)
- notion-meeting-intelligence: Prepare meeting materials with Notion context and Codex research; use when gathering context, drafting agendas/pre-reads, and tailoring materials to attendees. (file: /Users/fadelwaheed/.codex/skills/notion-meeting-intelligence/SKILL.md)
- notion-research-documentation: Research across Notion and synthesize into structured documentation; use when gathering info from multiple Notion sources to produce briefs, comparisons, or reports with citations. (file: /Users/fadelwaheed/.codex/skills/notion-research-documentation/SKILL.md)
- notion-spec-to-implementation: Turn Notion specs into implementation plans, tasks, and progress tracking; use when implementing PRDs/feature specs and creating Notion plans + tasks from them. (file: /Users/fadelwaheed/.codex/skills/notion-spec-to-implementation/SKILL.md)
- openai-docs: Use when the user asks how to build with OpenAI products or APIs and needs up-to-date official documentation with citations (for example: Codex, Responses API, Chat Completions, Apps SDK, Agents SDK, Realtime, model capabilities or limits); prioritize OpenAI docs MCP tools and restrict any fallback browsing to official OpenAI domains. (file: /Users/fadelwaheed/.codex/skills/openai-docs/SKILL.md)
- pdf: Use when tasks involve reading, creating, or reviewing PDF files where rendering and layout matter; prefer visual checks by rendering pages (Poppler) and use Python tools such as `reportlab`, `pdfplumber`, and `pypdf` for generation and extraction. (file: /Users/fadelwaheed/.codex/skills/pdf/SKILL.md)
- playwright: Use when the task requires automating a real browser from the terminal (navigation, form filling, snapshots, screenshots, data extraction, UI-flow debugging) via `playwright-cli` or the bundled wrapper script. (file: /Users/fadelwaheed/.codex/skills/playwright/SKILL.md)
- render-deploy: Deploy applications to Render by analyzing codebases, generating render.yaml Blueprints, and providing Dashboard deeplinks. Use when the user wants to deploy, host, publish, or set up their application on Render's cloud platform. (file: /Users/fadelwaheed/.codex/skills/render-deploy/SKILL.md)
- screenshot: Use when the user explicitly asks for a desktop or system screenshot (full screen, specific app or window, or a pixel region), or when tool-specific capture capabilities are unavailable and an OS-level capture is needed. (file: /Users/fadelwaheed/.codex/skills/screenshot/SKILL.md)
- security-best-practices: Perform language and framework specific security best-practice reviews and suggest improvements. Trigger only when the user explicitly requests security best practices guidance, a security review/report, or secure-by-default coding help. Trigger only for supported languages (python, javascript/typescript, go). Do not trigger for general code review, debugging, or non-security tasks. (file: /Users/fadelwaheed/.codex/skills/security-best-practices/SKILL.md)
- security-ownership-map: Analyze git repositories to build a security ownership topology (people-to-file), compute bus factor and sensitive-code ownership, and export CSV/JSON for graph databases and visualization. Trigger only when the user explicitly wants a security-oriented ownership or bus-factor analysis grounded in git history (for example: orphaned sensitive code, security maintainers, CODEOWNERS reality checks for risk, sensitive hotspots, or ownership clusters). Do not trigger for general maintainer lists or non-security ownership questions. (file: /Users/fadelwaheed/.codex/skills/security-ownership-map/SKILL.md)
- security-threat-model: Repository-grounded threat modeling that enumerates trust boundaries, assets, attacker capabilities, abuse paths, and mitigations, and writes a concise Markdown threat model. Trigger only when the user explicitly asks to threat model a codebase or path, enumerate threats/abuse paths, or perform AppSec threat modeling. Do not trigger for general architecture summaries, code review, or non-security design work. (file: /Users/fadelwaheed/.codex/skills/security-threat-model/SKILL.md)
- sentry: Use when the user asks to inspect Sentry issues or events, summarize recent production errors, or pull basic Sentry health data via the Sentry API; perform read-only queries with the bundled script and require `SENTRY_AUTH_TOKEN`. (file: /Users/fadelwaheed/.codex/skills/sentry/SKILL.md)
- spreadsheet: Use when tasks involve creating, editing, analyzing, or formatting spreadsheets (`.xlsx`, `.csv`, `.tsv`) using Python (`openpyxl`, `pandas`), especially when formulas, references, and formatting need to be preserved and verified. (file: /Users/fadelwaheed/.codex/skills/spreadsheet/SKILL.md)
<!-- SKILLS-AUTO:END -->

### How to use skills
- Trigger by explicit name: If the user writes `$skill-name` or mentions a skill by name, use that skill for the turn.
- Trigger by intent: If the request clearly matches a skill description, use that skill even without explicit naming.
- Read progressively: Open `SKILL.md` first, then only load referenced files needed for the task.
- Use minimal set: If multiple skills apply, use the smallest set that fully covers the request.
- Do not persist across turns: Re-evaluate skill selection each turn unless the user re-mentions it.

### Sync skills list
- Run `./scripts/sync_agents_skills.sh` from `/Users/fadelwaheed/Desktop/untitled folder` to refresh the auto-generated list between `SKILLS-AUTO` markers.
- Use this after adding, removing, or editing skills in `/Users/fadelwaheed/.codex/skills`.
