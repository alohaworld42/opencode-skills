---
name: human-google-search
description: >
  Perform a human-like Google search in the user's real Firefox browser using Selenium.
  Types the query character-by-character with random delays, accepts cookies, scrolls
  results, and returns structured JSON. Use when the user wants a "human" Google
  search that avoids obvious automation fingerprints, or wants results from their
  actual Firefox profile/browser.
---

# Human Google Search (Firefox)

## What this skill does

Runs `scripts/search.py`, which drives the user's installed Firefox (`C:\Program
Files\Mozilla Firefox\firefox.exe`) via Selenium/GeckoDriver. Behaviour mimics a
human: random pre-click pauses, character-by-character typing with variable
delays and occasional thinking pauses, cookie-banner handling, gradual scrolling.

## Requirements

- Python 3.10+
- `selenium` (GeckoDriver is auto-downloaded by Selenium Manager)
- Firefox installed at `C:\Program Files\Mozilla Firefox\firefox.exe`

Install deps if missing:
```
pip install selenium
```

## Usage

From the skill directory:

```
python scripts/search.py "your query" --max-results 10 --lang de --output results.json
```

Options:
- `QUERY` (positional) search terms
- `--max-results N` (default 10)
- `--lang de|en` (default de) picks google.de / google.com
- `--headless` run without a visible window (less human-like)
- `--output FILE` write JSON to file (also printed to stdout)
- `--screenshot FILE` save a PNG of the results page
- `--scroll` / `--no-scroll` (default scroll on)

Output JSON shape:
```json
{
  "query": "...",
  "lang": "de",
  "count": 8,
  "results": [{"title": "...", "url": "...", "snippet": "..."}],
  "final_url": "https://www.google.com/search?q=..."
}
```

## Notes / limitations

- Google's DOM changes frequently; selectors are best-effort. If extraction returns
  0 results, inspect the saved screenshot and update `extract_results()`.
- Google may show a bot challenge ("/sorry/"). The script waits up to 120s for you
  to solve it manually in the open Firefox window; results are returned afterwards.
- A persistent profile is reused under `%LOCALAPPDATA%\\human-google-search\\firefox-profile`
  so cookies and reputation accumulate across runs. Delete it to start fresh.
- Running headless or too fast may trigger Google's bot checks. Keep delays.
- Only one Firefox instance controlled by this script at a time.
- Do not run in parallel with other Selenium Firefox sessions.
EOF