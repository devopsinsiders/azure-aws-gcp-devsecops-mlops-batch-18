# Azure Unused Resource Extraction & Approval-Driven Deletion

A safe, auditable, two-phase automation for discovering orphaned Azure resources across subscriptions using your active local `az login` session, gating cleanup behind human-in-the-loop approval, and executing dependency-ordered deletions with pre-delete validation and dry-run support.

---

## Documentation

| Document | Purpose |
| :--- | :--- |
| [High-Level Design (HLD)](./HLD.md) | Architecture, scope, governance guardrails, and end-to-end operational flow |
| [Low-Level Design (LLD)](./LLD.md) | Repository layout, `config.json` & report schemas, exact `az` CLI queries, state machine, and test plan |
| [Diagram Sources](./docs/diagrams/) | Editable Mermaid (`.mmd`) source files and high-DPI `.png` renders |

---

## Architecture Overview

![High-Level Architecture](./docs/diagrams/01-high-level-architecture.png)

### Key Safety Guardrails
- **Zero-Friction Local Auth**: Uses your existing `az login` token cache (`az account show`) — no hardcoded credentials or secrets.
- **Approval Gate**: Extraction outputs a CSV report with `ApprovalStatus = PENDING`; only rows explicitly marked `APPROVED` are eligible for deletion.
- **Dry-Run by Default**: Deletion previews actions without mutating Azure unless `--execute` is explicitly supplied.
- **TOCTOU Protection**: Re-queries live Azure state and resource locks immediately before deleting any item.
- **Blast-Radius Controls**: Production subscriptions (e.g., `corp-prod-01`) are protected by default, and a configurable `max_deletions_per_run` circuit breaker prevents accidental mass deletion.

---

## End-to-End Workflow

![End-to-End Sequence](./docs/diagrams/02-end-to-end-sequence.png)

### 1. Extract Unused Resources (Phase 1)
Queries enabled subscriptions for unattached managed disks, unassociated public IPs, unattached NICs, unused NSGs, idle App Service Plans, and empty Resource Groups, while respecting `DoNotDelete` tags and Azure Resource Locks:
```powershell
python src/extract_unused.py --config config/config.json --output reports/unused_resources.csv
```

### 2. Review & Approve (Phase 2)
Open `reports/unused_resources.csv`, review `ReasonUnused` and `ExclusionReason`, and set `ApprovalStatus` to `APPROVED` (or `REJECTED`) for each row.

### 3. Validate & Delete (Phase 3)
```powershell
# Safe dry-run preview (default)
python src/delete_approved.py --report reports/unused_resources.csv

# Live execution (deletes only APPROVED & verified-unused resources)
python src/delete_approved.py --report reports/unused_resources.csv --execute
```

---

## Resource Lifecycle & Deletion Order

### Lifecycle State Machine
![Resource Lifecycle State Machine](./docs/diagrams/03-resource-lifecycle-state.png)

### Dependency-Safe Deletion Order
Resources are deleted in strict dependency order to avoid `InUse` or parent-child lock errors:

![Dependency-Safe Deletion Order](./docs/diagrams/04-dependency-deletion-order.png)

---

## Project Structure

```text
FindUnusedResouresAzure/
├── README.md
├── HLD.md
├── LLD.md
├── docs/
│   └── diagrams/
│       ├── 01-high-level-architecture.mmd / .png
│       ├── 02-end-to-end-sequence.mmd / .png
│       ├── 03-resource-lifecycle-state.mmd / .png
│       └── 04-dependency-deletion-order.mmd / .png
├── config/
│   └── config.json                 # Target subscriptions, exclusion tags, circuit breaker
├── src/
│   ├── az_client.py                # Azure CLI wrapper with retries & JSON parsing
│   ├── extract_unused.py           # Phase 1: Discovery & CSV/JSON report generation
│   ├── delete_approved.py          # Phase 3: TOCTOU validation, ordered deletion & audit
│   └── models.py                   # Data models & schema constants
├── reports/                        # Generated extraction reports
├── logs/                           # Immutable JSONL deletion audit logs
└── tests/                          # Unit tests with mocked `az` CLI responses
```
