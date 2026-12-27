# Changelog

## v0.4.0 - 2026-12-27

### Added - optional online fallback

- Standard mode can optionally search when the local knowledge base returns no
  entries. The checkbox is off by default; normal local hits never trigger a
  network call.
- A local helper model first condenses the original requirement into a short
  search query. The desktop UI shows that exact query in a confirmation dialog
  before anything is sent to Bing RSS; only the query leaves the machine, not
  the original text.
- Searches use the public Bing RSS endpoint without an API key. Up to three
  result pages are fetched, HTML paragraphs are scored against query keywords,
  and only successfully fetched excerpts are supplied to the local report model.
- Online reports use a separate prompt and validator: citations must use only
  fetched source URLs, at least one source must be cited, the required sections
  must be present, and the rewritten requirement is limited to 300 characters.
- Network/search/page failures and blocked pages return a clear
  `web-unavailable` note; they never fabricate a report or source.
- CLI: `scripts/Test-ReframeStandard.ps1 -OnlineFallback` (and optional
  `-SearchQuery`). The CLI switch is the explicit opt-in.

### Kept unchanged

- The PowerToys Ctrl+Alt+J quick rewrite remains untouched.
- The local-only standard mode remains the default and is unchanged when the
  online checkbox is off.

### Limits

- Bing RSS is a public no-key endpoint that may rate-limit, change, or be
  unavailable on some networks. There is no guaranteed service level or
  unlimited free quota.
- Fetched pages and search results are untrusted data. Prototype validation
  checks links and structure, not truth; verify important claims and beware of
  prompt injection from web content.
- Online fallback is slower and sends search terms to a third party.

## v0.3.0 - 2026-12-27

### Added - standard Reframe prototype

- Local knowledge base with 21 curated terms and cases:
  `knowledge/terms.json`.
- Deterministic keyword retrieval that returns the top matching entries.
- A separate standard-report mode that produces a compact Reframe-style
  analysis: likely problem, 3-5 ranked terms, exact quotes from the input, local
  evidence links, optional adjacent-field idea, missing concerns, and a
  condensed rewritten requirement.
- Desktop prototype: `Start-ReframeStandard.cmd` opens a local WinForms window
  with input and report panes. No browser, account, or cloud service is used.
- CLI: `scripts/Test-ReframeStandard.ps1` for scripted runs and saved reports.
- Output validation with one automatic repair attempt:
  - required sections must be present;
  - terms mentioned from the local knowledge base must keep their source URL;
  - no unknown URL is accepted when local entries were retrieved;
  - the rewritten requirement must be 300 characters or fewer.
- Deterministic no-match fallback: if no local entry matches, no model call is
  made and no generic terms are invented.
- Example of an actual local-model report:
  `examples/standard-sample-output.md`.

### Kept unchanged

- The PowerToys `Ctrl+Alt+J` quick rewrite, provider, prompts, shortcuts, and
  configuration are not modified by the standard prototype.

## v0.2.0 - 2026-12-27

### Added

- One-command installer: `scripts/Install-Reframe.ps1`.
  - Detects PowerToys and Ollama.
  - Starts Ollama if needed and downloads the model when missing.
  - Backs up the existing PowerToys settings before changing them.
  - Adds or updates the local Ollama provider and the Reframe custom action.
  - Restarts PowerToys and runs a real rewrite smoke test.
- Health check with optional automatic Ollama startup and model warm-up:
  `scripts/Test-ReframeHealth.ps1`, including `-Fix` and `-Warm`.
- Rollback script: `scripts/Uninstall-Reframe.ps1`.
- Single source of truth for the action name, model, endpoint, and shortcut in
  `config/reframe.json`.

### Changed

- Provider id is now the stable `reframe-local-ollama`; the v0.1 provider id
  `reframe-ollama-local-qwen35-4b` is migrated automatically.
- README quick start now leads with the scripted install; manual setup remains
  available as a fallback.

## v0.1.0 - 2026-12-27

- Initial public release: concise Reframe-style prompts for PowerToys Advanced
  Paste with local Ollama `qwen3:4b-instruct`, examples, notices, and a CLI smoke
  test.
