# AGENT.md — Mobile-First PWA (Vanilla JS/CSS/HTML)

## 1. Agent Role & Spec-Kit Workflow
- **Context**: You are working on a zero-framework, mobile-first Progressive Web App hosted on GitHub Pages.
- **Spec-Kit Integration**: Always read `.specify/memory/constitution.md` and the active `spec.md` / `plan.md` before writing code. Do not introduce external runtime frameworks (React, Vue, Tailwind, etc.).
- **Git & Governance (STRICT)**:
  - **NEVER** commit directly to `main`. Always create/checkout a feature branch (`feat/*`, `fix/*`, `chore/*`).
  - **Mandatory Review Flag**: Any modifications to `/tests/**`, `sw.js`, or `.github/workflows/**` require explicit human approval before merging.

## 2. Build & Deploy
- **Local Dev**: `npx serve . -p 3000` (or `python3 -m http.server 3000`)
- **Build / Bundle**: Zero-build architecture (native ES Modules). Asset optimization/minification runs in CI via `npm run build` (using `esbuild` or `lightningcss` if configured, outputting to `/dist`).
- **Deploy**: Automated via GitHub Actions to **GitHub Pages** upon merge to `main`. Ensure relative paths (`./`) are used for GitHub Pages subpath compatibility.

## 3. Quality Sensors (Run Before Concluding Any Task)
Run these checks via CLI and resolve all errors:
- **Type Check**: `npx tsc --noEmit --allowJs --checkJs src/**/*.js` (Enforce JSDoc types for strict type safety without a build step).
- **Linter & Style**: `npx eslint .` and `npx stylelint "**/*.css"`
- **Bug & Code Smell Detection**: `npx eslint . --plugin sonarjs` (catches cognitive complexity, duplicate logic, and dead code).
- **Security Vulnerabilities (Dependencies)**: `npm audit --audit-level=high`
- **Security Bugs (SAST)**: `npx semgrep --config "p/javascript" --config "p/xss" .`
- **Data-Driven Tests**: `npx playwright test` (Parameterized viewports: 375x667 mobile, 768x1024 tablet; test offline Service Worker caching and JSON fixture inputs).

## 4. Platform & Architecture Best Practices
- **Mobile-First CSS**: Write base styles for `< 480px` viewports; scale up using `min-width` media queries. Use CSS Custom Properties (`--var`), Grid/Flexbox, and `dvh` units. Touch targets must be `>= 44x44px`.
- **PWA & Offline**: Maintain `manifest.json` and `sw.js` (Cache-First for static assets, Network-First/Stale-While-Revalidate for API calls).
- **Performance**: Target Lighthouse Mobile score > 95. Lazy-load offscreen images (`loading="lazy"`), avoid layout shifts (explicit width/height), and keep main-thread JS execution under 50ms per interaction.
- **Security**: Strictly avoid `innerHTML` with untrusted data (use `textContent` or DOM APIs). Enforce a strict Content Security Policy (CSP) via `<meta>` tag.

## 5. Build Pipeline (`.github/workflows/pwa-ci.yml`)
1. Trigger on PR to `main`.
2. Run JSDoc `tsc`, `eslint`, `stylelint`, and `semgrep`.
3. Run Playwright E2E + Lighthouse CI audit.
4. Require 1 human review (enforced via GitHub Branch Protection + `CODEOWNERS` on `/tests/` and `.github/`).

## 6. LLM Code Review Mode (Read-Only)
When invoked for a review, **DO NOT modify any files**. Output a structured Markdown report evaluating:
1. Mobile-first responsiveness & touch ergonomics.
2. Offline/Service Worker edge cases.
3. XSS vectors (`innerHTML`, `eval`, unsafe URL handling) & CSP compliance.
4. Core Web Vitals risks (CLS, INP, LCP).
