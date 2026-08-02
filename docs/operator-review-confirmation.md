# Operator Review and Confirmation

Last updated: 2026-08-02

## Purpose

The current validation workspace displays extracted fields, source snippets,
confidence, and rule results, but the operator cannot correct an extraction or
explicitly finish a review. The first pilot needs a small auditable workflow
that turns a machine-generated report into an operator-reviewed result.

## Implementation Status

Implemented on 2026-08-02:

- persisted top-level field overrides with the machine extraction preserved;
- effective-value rule reruns without overwriting normalized OCR output;
- authenticated override, remove, revalidate, and confirm API routes;
- confirmation blocking while corrected values are pending or error-level
  validation issues remain;
- `confirmed` and `confirmed_with_exceptions` decisions with operator, time,
  report revision, and comment;
- frontend controls for correcting existing fields, adding OCR-missed fields,
  restoring machine values, rerunning rules, and confirming the review;
- history/response metadata for review status and confirmation time.

Line-item editing, multi-user approval, and signatures remain outside this
first slice.

## Evidence From the Current Pilot Flow

The clean portable E2E run on `Denkim 03` completed as `validated`, restored
after backend restart, and showed all six uploaded documents. The addendum
buyer was not extracted, so `R002` was skipped even though the operator could
inspect the source document and the consignee value found elsewhere in the
pack.

This means a read-only `Confirm` button is not enough. The minimum useful flow
is:

```text
machine extraction -> operator correction -> rule rerun -> operator confirmation
```

## MVP Workflow

1. A new validation run starts with review status `pending_review`.
2. The operator reviews extracted fields and rule evidence by document.
3. The operator may override an extracted top-level field and must provide a
   short reason.
4. Original OCR text, extracted value, confidence, and evidence remain
   immutable and visible next to the override.
5. Validation rules are rerun against the effective values: operator override
   first, machine-extracted value otherwise.
6. The operator confirms the latest report as either:
   - `confirmed` when no unresolved blocking issue remains;
   - `confirmed_with_exceptions` when the operator explicitly accepts visible
     warnings, skips, or source-document gaps.
7. The confirmed result records the user, timestamp, report revision, and an
   optional review comment.

## Data Requirements

Store operator input separately from machine output. Do not overwrite OCR or
normalized extraction payloads.

Minimum persisted records:

- field override: pack, document, field key, original value, override value,
  reason, user, created/updated timestamps;
- review decision: pack, report, status, comment, user, confirmed timestamp;
- report revision or equivalent link proving which validation result was
  confirmed.

## API Slice

Recommended minimal endpoints:

```text
PUT  /api/validation-runs/{pack_id}/documents/{document_id}/fields/{field_key}/override
DELETE /api/validation-runs/{pack_id}/documents/{document_id}/fields/{field_key}/override
POST /api/validation-runs/{pack_id}/revalidate
POST /api/validation-runs/{pack_id}/confirm
```

All endpoints require the authenticated operator session. Responses should
return the updated validation-run shape so the frontend does not need to merge
partial report state.

## Frontend Slice

- Add `Correct value` beside each supported extracted field.
- Show machine value and operator override together.
- Require an override reason before saving.
- Add `Rerun checks` when overrides have changed.
- Add a final review panel with blocking issues, accepted exceptions, comment,
  and `Confirm review`.
- Show the confirmed user and time in history and restored runs.

## First Implementation Boundary

Include top-level document fields first because the current Denkim gap is a
missing party field. Keep line-item editing, multi-user approval, digital
signatures, and document-file replacement outside the first slice.

Confirmation is an internal workflow decision, not a customs declaration,
electronic signature, or legal approval.

## Acceptance Scenario

1. Run the Denkim pack and observe the missing addendum buyer/R002 comparison.
2. Add an operator override for the addendum buyer with a reason.
3. Rerun validation and verify that `R002` uses the effective corrected value.
4. Confirm the resulting report.
5. Restart the portable backend and verify that the override, report revision,
   confirming user, timestamp, and final review status are restored.
