# Five-pack source regression — 2026-12-02

Real local OCR, a separate SQLite store per pack, AI disabled. No client
documents or detailed reports are shipped. These are rule outcomes, **not
measured OCR accuracy**. No processing failures; all five reports survived
reopening the application context. None was fully checked.

| Pack | Passed / 27 | Errors | Warnings | Skipped | Seconds |
|---|---:|---:|---:|---:|---:|
| Paini 07 | 17 | 2 | 2 | 6 | 109.1 |
| Aierfuke 05 | 20 | 1 | 2 | 4 | 54.2 |
| Denkim 03 | 20 | 1 | 1 | 5 | 81.5 |
| tianrun 57 | 24 | 0 | 0 | 3 | 44.1 |
| Hugestone 1 | 13 | 4 | 2 | 8 | 53.5 |

Compared by rule with the preceding local runs:

- Paini: R006, R024, R025 and R026 now pass (13 → 17). The contract ID stops
  before the date; delivery terms are a separate field. R006 compares the
  trade term, not the port. BL values come from the BL, not the packing list.
  Empty drum/pallet weights and both COAs' manufacturing dates remain absent.
- Aierfuke and Hugestone: R014 is missing data, R016 is skipped, instead of
  passing from a tare previously calculated from the same gross/net figures.
  Their comparison runs predate the tare correction; Paini's pre-fix 13/27
  already included it. No other rule status changed on these two packs.
- Denkim and tianrun: no rule-status changes.

136 backend tests passed; the frontend coverage and optional-payment rendering
checks passed. Runtime measurements include concurrent work, not a benchmark.
Use `scripts/check-real-pack.py` for fresh isolated runs and
`scripts/summarize-pilot-baseline.ps1` for a **local-only** detailed baseline.
