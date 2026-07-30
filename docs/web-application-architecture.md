# Web Application Architecture

## Recommendation

For this product, the right implementation foundation is still a **React web UI plus a separate FastAPI backend**.

For the first real client pilot, the right delivery model is now **desktop/offline-first**, with the web stack retained as:

- the shared UI/API foundation;
- an internal development and validation runtime;
- a local workstation bridge;
- a possible on-prem team deployment later.

The current web stack should not be positioned as a public SaaS deployment for sensitive client documents.

## Where Web Still Helps

### 1. Centralized updates

- backend rules can be updated without reinstalling software on every workstation;
- UI changes, rule changes, and OCR pipeline changes can be rolled out centrally;
- security fixes can be applied faster.

### 2. Better scaling path

- file upload traffic, OCR jobs, and validation jobs can be scaled separately;
- heavy document processing can run in worker queues;
- storage, API, and UI can evolve independently.

### 3. Better security controls

- documents stay in a controlled server-side environment;
- access control can be managed centrally;
- audit logs and retention rules are easier to enforce;
- integrations with SSO, VPN-only access, and private storage are simpler.

## Recommended Deployment Model

For customs and commercial documents, use this order:

1. Offline desktop/workstation app for the first real client pilot.
2. Localhost Docker workstation stack as an interim bridge.
3. Client-controlled on-prem internal web platform for team use.
4. Private cloud only after a separate security and legal review.

The on-prem/internal web model should be:

- `frontend` served inside the corporate perimeter;
- `backend API` behind reverse proxy and authentication;
- `PostgreSQL` for metadata and validation history;
- `object storage` for source files and OCR outputs;
- `background workers` for OCR, normalization, and validation;
- optional `private OCR provider` or tightly controlled external OCR integration.

Public SaaS is out of scope for the August sensitive-data pilot.

## Security Notes

### Data at rest

- encrypt object storage and database volumes;
- separate raw documents from normalized extracted data;
- store file hashes for integrity checks.

### Data in transit

- TLS everywhere;
- signed upload/download URLs if object storage is exposed indirectly;
- internal service-to-service authentication.

### Access control

- role-based access for operators, reviewers, and admins;
- tenant or customer isolation if multiple legal entities will use the system;
- audit trail for upload, view, validation, and override actions.

### Sensitive integrations

- if using external OCR, do not send every document by default without contractual and legal review;
- plan a switchable OCR adapter so you can replace providers later.

## When Desktop Would Be Better

Desktop is justified because the current pilot now treats these as mandatory:

- strict offline work with no internal server;
- legal or policy restrictions against server-side document storage;
- workstation-local OCR and validation as a hard requirement.

For the first pilot, this means a desktop shell around the existing React/FastAPI workflow. For future team use, a hybrid model can still be considered.

## Recommended Technical Split

### Frontend

- React + Vite
- upload workflow
- validation report UI
- manual review and override screens

### Backend

- FastAPI
- REST API for upload, pack management, schema registry, validation jobs, and reports
- adapters for OCR and storage

### Workers

- queue-driven tasks for OCR, extraction, normalization, and validation
- isolated from public request cycle

## Update Strategy

- use semantic versioning for API and schema contracts;
- keep JSON Schema versioned separately from UI and backend releases;
- add migration strategy for stored normalized documents and validation reports.
