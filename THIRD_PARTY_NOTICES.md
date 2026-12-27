# Third-party notices

This is an unofficial configuration recipe. It is not affiliated with or endorsed by Microsoft, Cursor, Ollama, or the Qwen team.

This repository does not bundle the applications or model files listed below. Install them from their respective sources and follow their licenses.

- **Microsoft PowerToys** — MIT License. The Advanced Paste, Paste with AI, custom actions, and its command-line interface are used as the host application.
  - https://github.com/microsoft/PowerToys
  - https://learn.microsoft.com/en-us/windows/powertoys/advanced-paste
- **Ollama** — MIT License. Local model runtime and `/api/chat` endpoint.
  - https://github.com/ollama/ollama
- **Qwen3 4B Instruct (`qwen3:4b-instruct`)** — Apache License 2.0, as reported by `ollama show qwen3:4b-instruct --license` for the tested tag.
  - https://ollama.com/library/qwen3:4b-instruct
- **Reframe concept** — inspiration for the name and the plain-language-to-expert-language idea comes from the Reframe skill in `cursor/plugins` (`pstack/skills/reframe`).
  - https://github.com/cursor/plugins/tree/main/pstack/skills/reframe
  - The upstream repository does not declare a license at the time of publication. This repository therefore does not redistribute its `SKILL.md` or other upstream files. The prompt texts here are the project author's shorter adaptation for in-place tone rewriting and are released under this repository's MIT License.

Trademarks and product names belong to their respective owners.

The optional standard-mode knowledge base (`knowledge/terms.json`) contains short original summaries of public documentation and links to the referenced sources. Those sources remain subject to their own terms and licenses; the links are provided for attribution and further reading.

The optional v0.4.0 online fallback does not bundle a search API. When the user explicitly opts in, it requests public Bing RSS search results and reads a small number of result pages. Bing and those third-party pages remain subject to their own terms, availability, and privacy practices. No claim of unlimited or guaranteed free search access is made.
