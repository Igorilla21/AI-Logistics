# Security Dependency Pass

Last updated: 2026-07-30

## Decision

The August client pilot should not be positioned as a public cloud or generic SaaS deployment.

The safer delivery posture is:

1. **Client-facing target:** offline desktop/workstation application.
2. **Engineering bridge:** local self-hosted web stack on the same workstation or inside the client's private network.
3. **Avoid for first client data:** public internet-facing cloud deployment.

The core reason is not only technical security. Customs and commercial documents are sensitive, and the buying decision will be shaped by whether the client believes documents can leak. An offline local app is easier to explain and easier to trust.

## Current Web Stack Security Posture

The current pilot web stack already has useful security foundations:

- React frontend served by Nginx;
- FastAPI backend reachable through `/api`;
- PostgreSQL runtime for pilot history;
- local Tesseract OCR inside the backend image;
- Docker volumes for PostgreSQL, uploads, OCR temp files, and OCR output;
- bootstrap authentication;
- open registration disabled after the first user by default in the pilot compose file.

This is acceptable for local/internal pilot testing, but it is not yet enough for a real internet-facing deployment with client documents.

## Deployment Risk Levels

| Deployment option | Data location | Security read | Recommendation |
|---|---|---|---|
| Offline desktop app | Client workstation only | Best trust story; smallest external exposure | Target for first real client pilot |
| Localhost Docker workstation stack | Client workstation, Docker volumes | Good technical bridge; less polished than native desktop | Acceptable interim pilot mode |
| On-prem internal web app | Client-controlled server/network | Acceptable if IT controls server, TLS, backups, access | Possible for larger client pilot |
| Private cloud web app | Hosted server controlled by us or client | Requires mature controls and legal/process work | Later, not first sensitive pilot |
| Public SaaS | Internet-facing multi-user app | Highest security, compliance, and trust burden | Out of scope for August pilot |

## Main Risks

| Risk | Why it matters | Current status | Required control |
|---|---|---|---|
| Client trust gap | "Web" can sound like documents leave the company | Open | Position pilot as offline/local-first |
| Raw document storage | Uploads, OCR temp, and OCR output contain sensitive commercial data | Partially controlled by Docker volumes | Define data location, retention, cleanup, and deletion |
| Weak deployment secrets | Default local passwords or broad origins can expose data | Open | Require strong secrets and explicit origin configuration |
| Auth is pilot-grade | Basic internal auth exists, but not full lifecycle/audit/SSO | Partially implemented | Add admin onboarding/offboarding, session policy, audit expectations |
| File upload/OCR attack surface | PDFs/images can be large, malformed, or hostile | Open | Add upload size/type limits and OCR timeout policy |
| Retention is undefined | Sensitive files can remain longer than expected | Open | Add retention settings and "delete case data" workflow |
| Backup exposure | Backups can leak the same data as production | Open | Document backup location and encryption expectations |
| Logs may reveal data | OCR/extraction logs can accidentally include snippets | Open | Keep logs structured and avoid raw document text in production logs |
| Dependency vulnerabilities | Frontend/backend dependencies can introduce known CVEs | Recently checked for frontend lockfile | Add repeatable dependency audit gate |
| Internet egress | External OCR or telemetry would violate the offline promise | Open for future integrations | Default to local OCR and document no-network mode |

## Required Controls Before Real Client Data

Minimum controls for any real pilot:

1. Confirm the deployment mode in writing: offline desktop, localhost workstation stack, or on-prem internal web.
2. Keep OCR local unless a separate client-approved external OCR agreement exists.
3. Define exact data directories for uploads, OCR temp files, OCR output, database, reports, and exports.
4. Add upload size limits, supported file type checks, and OCR timeout/concurrency limits.
5. Disable public self-registration after bootstrap.
6. Require strong admin credentials and document who owns the admin account.
7. Set retention policy: manual delete, automatic cleanup, and backup behavior.
8. Add a "delete shipment/case data" operating procedure before live client use.
9. Run dependency audit for frontend and backend before pilot handoff.
10. Verify that the app can run without internet access for the target workflow.

## Web-Specific Controls

If the web stack is used beyond localhost, require:

- TLS termination at a trusted reverse proxy;
- backend reachable only through internal Docker/network routing, not directly exposed;
- `DYNNO_ALLOWED_ORIGINS` set to the exact frontend origin;
- PostgreSQL not exposed to the public network;
- no default PostgreSQL password;
- private network/VPN access for the pilot;
- documented backup and disk encryption policy;
- server patching owner and update cadence;
- request/run IDs for audit and incident investigation.

## Desktop/Offline Acceptance Gates

The first desktop/offline pilot build is acceptable when:

- the user can install and run the app without Docker knowledge;
- document upload, OCR, normalization, validation, and report generation work with no internet;
- the app stores data under an explicit local application data directory;
- the user can delete a shipment and its source/OCR/report artifacts;
- startup/shutdown of the local API is automatic;
- no external OCR, telemetry, or update check runs during validation unless explicitly enabled;
- the build includes a short security note explaining where data is stored.

## Dependency Audit Gate

Before each pilot handoff:

- run frontend package audit;
- run backend dependency audit or vulnerability scan;
- rebuild Docker/native packaging from clean lockfiles;
- record the audit date and result in the release notes;
- do not upgrade broad dependency ranges during a client handoff unless the fix is security-related or verified by tests.

## Recommendation

For August, proceed with **desktop/offline-first** as the client-facing promise and keep the web stack as the implementation foundation and fallback local workstation mode.

This gives the project a stronger security story without throwing away the existing React/FastAPI work.
