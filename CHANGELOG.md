# Changelog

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
