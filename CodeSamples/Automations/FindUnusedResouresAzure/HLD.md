# High-Level Design (HLD): Azure Unused Resource Extraction & Approval-Driven Deletion

## 1. Executive Summary
Cloud environments accumulate orphaned and unused Azure resources over time (such as unattached managed disks, unassociated public IPs, unused NICs, empty resource groups, and orphaned NSGs), leading to unnecessary cloud spend and a larger security/governance footprint.

This automation provides a **two-phase, approval-gated workflow** that:
1. **Extracts** unused Azure resources across one or more subscriptions using the operator's active local `az login` session (or federated CI/CD identity).
2. **Enforces human-in-the-loop approval** before any destructive action is taken.
3. **Executes safe, idempotent deletion** with pre-delete re-validation, dry-run support, and an immutable audit trail.

---

## 2. Objectives & Non-Goals

### 2.1 Objectives
- **Zero-Friction Local Auth**: Leverage the existing local `az login` session (`az account show` / `az account list`) without requiring hardcoded secrets or separate service principal setup for local runs.
- **Multi-Subscription Visibility**: Scan across enabled subscriptions (e.g., `corp-dev-01`, `corp-uat`, `corp-prod-01`) with per-subscription targeting and blast-radius controls.
- **Safety First (Approval Gate)**: Never delete a resource automatically on discovery. Every deletion requires explicit approval.
- **TOCTOU Protection**: Re-verify that a resource is still unused and unlocked immediately before deletion.
- **Auditability**: Produce structured reports (CSV/JSON) for reviewers and timestamped execution logs for compliance.

### 2.2 Non-Goals
- Automatic rightsizing or live deletion of running compute (e.g., running VMs, active AKS nodes, active databases).
- Modifying application configurations or Azure RBAC assignments.

---

## 3. Scope of Resources

### 3.1 In-Scope Resource Types (Phase 1)
| Resource Type | Unused Condition | Cost / Risk Impact |
| :--- | :--- | :--- |
| **Managed Disks** | `diskState == 'Unattached'` | Direct monthly storage billing |
| **Public IP Addresses** | `ipConfiguration == null` | Hourly/monthly static IP charges + dangling DNS risk |
| **Network Interfaces (NICs)** | `virtualMachine == null` and `privateEndpoint == null` | Configuration clutter / IP exhaustion |
| **Network Security Groups (NSGs)** | No associated `networkInterfaces` and no associated `subnets` | Governance & policy clutter |
| **App Service Plans** | `numberOfSites == 0` | Direct compute billing for idle plans |
| **Empty Resource Groups** | Contains `0` resources | Organizational clutter |
| **Snapshots** *(Optional / Age-gated)* | Older than configured retention threshold (e.g., `> 90 days`) and not tagged to keep | Storage cost |

### 3.2 Exclusions & Guardrails
- **Protection Tags**: Resources or Resource Groups tagged with `DoNotDelete=true`, `Keep=true`, or matching configured exclusion rules are flagged as `EXCLUDED` (or skipped from deletion candidates).
- **Azure Resource Locks**: Any resource under a `CanNotDelete` or `ReadOnly` lock is flagged and blocked from deletion.
- **Environment Protection**: Production subscriptions (e.g., `corp-prod-01`) can require explicit opt-in flags (`--include-prod` or `--subscription`) and stricter approval thresholds.

---

## 4. High-Level Architecture

![High-Level Architecture](./docs/diagrams/01-high-level-architecture.png)

> *Source: [01-high-level-architecture.mmd](./docs/diagrams/01-high-level-architecture.mmd)*

### 4.1 Component Breakdown
1. **Authentication & Context Layer**
   - Validates `az login` session via `az account show`.
   - Enumerates target enabled subscriptions (`corp-dev-01`, `corp-uat`, `corp-prod-01`) or filters to a user-specified subscription.
2. **Discovery & Extraction Engine**
   - Queries Azure Resource Manager via Azure CLI (`az`) for each in-scope resource type.
   - Evaluates exclusion tags and Azure Resource Locks (`az lock list`).
3. **Reporting & Artifact Store**
   - Exports a human-readable CSV (for spreadsheet/PR review) and machine-readable JSON with `ApprovalStatus = PENDING`.
4. **Approval Gate (Human-in-the-Loop)**
   - **Local Workflow**: Reviewer updates `ApprovalStatus` to `APPROVED` or `REJECTED` in the generated CSV (or approves interactively in CLI).
   - **CI/CD Workflow (Future Extension)**: Report attached to a Git PR or Azure DevOps / GitHub Actions Environment Approval gate.
5. **Pre-Delete Validator & Dry-Run Engine**
   - Reads the approved report, re-queries Azure live state to confirm the resource is still unused and unlocked (mitigating Time-Of-Check to Time-Of-Use race conditions).
   - Supports `--dry-run` to preview exact deletions without mutating Azure.
6. **Execution & Audit Logger**
   - Executes deletions in dependency-safe order (NICs → Public IPs → NSGs → Disks → Snapshots → App Service Plans → Empty Resource Groups).
   - Records every outcome (`SUCCESS`, `SKIPPED`, `FAILED`) in an immutable audit log.

---

## 5. End-to-End Operational Flow

![End-to-End Operational Sequence](./docs/diagrams/02-end-to-end-sequence.png)

> *Source: [02-end-to-end-sequence.mmd](./docs/diagrams/02-end-to-end-sequence.mmd)*

---

## 6. Security, Governance & Reliability Controls
- **Least Privilege**: Extraction only requires `Reader` permissions; deletion requires `Contributor` (or resource-specific delete permissions) only when executing Phase 3.
- **No Credential Storage**: Uses the local `az login` token cache; no secrets or PATs stored in code or config files.
- **Blast-Radius Circuit Breaker**: Configurable `max_deletions_per_run` cap to prevent accidental mass deletion from malformed reports.
- **Idempotency**: Deleting an already-deleted resource (`404 NotFound`) is treated as a safe, idempotent skip rather than a fatal error.
- **Non-Destructive Default**: Deletion script defaults to `--dry-run`; live deletion requires an explicit `--execute` flag.
