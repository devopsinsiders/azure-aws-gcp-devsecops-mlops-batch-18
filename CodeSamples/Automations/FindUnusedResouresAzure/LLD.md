# Low-Level Design (LLD): Azure Unused Resource Extraction & Approval-Driven Deletion

## 1. Environment & Prerequisites
Based on the local environment verification:
- **Authentication**: Uses existing local `az login` session (`az account show`).
- **Visible Enabled Subscriptions**:
  - `corp-prod-01` (`1075ec7a-b17a-4f37-bf3f-9d68c4506dc1`, Default)
  - `corp-uat` (`9cc67200-4480-4e23-8e50-937c7015a2ca`)
  - `corp-dev-01` (`bc9d2c5e-f99f-4142-8f22-8f6dae37180d`)
- **CLI Dependencies**:
  - Azure CLI (`az`) — uses core `az` commands (`disk`, `network`, `group`, `appservice`, `lock`, `resource`), so no additional `az` extensions (like `resource-graph`) are required out of the box.
  - Runtime: Python 3.10+ (standard library `subprocess`, `json`, `csv`, `argparse`, `logging`, `datetime`, `pathlib`) or PowerShell 5.1+/7+. Python is recommended for cross-platform portability (local Windows + Linux CI/CD runners).

---

## 2. Proposed Repository Structure

```text
FindUnusedResouresAzure/
├── HLD.md
├── LLD.md
├── config/
│   └── config.json                 # Target subscriptions, exclusion tags, thresholds, circuit breaker
├── src/
│   ├── az_client.py                # Wrapper around `az` CLI subprocess calls with retries & JSON parsing
│   ├── extract_unused.py           # Phase 1: Discovery, lock/tag filtering, CSV/JSON report generation
│   ├── delete_approved.py          # Phase 3: Report parsing, TOCTOU re-check, ordered deletion, audit log
│   └── models.py                   # Dataclasses & schema constants
├── reports/                        # Generated extraction reports (gitignored)
├── logs/                           # Audit logs & execution logs (gitignored)
└── tests/
    ├── test_extract.py             # Unit tests with mocked `az` JSON outputs
    └── test_delete.py              # Unit tests for approval parsing, order, dry-run, circuit breaker
```

---

## 3. Configuration Schema (`config/config.json`)

```json
{
  "subscriptions": [
    "bc9d2c5e-f99f-4142-8f22-8f6dae37180d",
    "9cc67200-4480-4e23-8e50-937c7015a2ca"
  ],
  "protect_subscriptions": [
    "1075ec7a-b17a-4f37-bf3f-9d68c4506dc1"
  ],
  "resource_types": [
    "managed_disk",
    "public_ip",
    "nic",
    "nsg",
    "app_service_plan",
    "empty_rg"
  ],
  "exclusion_tags": {
    "DoNotDelete": ["true", "yes", "1"],
    "Keep": ["true", "yes", "1"]
  },
  "snapshot_max_age_days": 90,
  "max_deletions_per_run": 50,
  "retry": {
    "max_attempts": 3,
    "backoff_seconds": 2
  }
}
```
> **Note**: `corp-prod-01` (`1075ec7a-...`) is placed in `protect_subscriptions` by default so it is only scanned/deleted when explicitly passed via `--subscriptions`.

---

## 4. Data Schemas

### 4.1 Extraction Report Schema (`reports/unused_resources_<YYYYMMDD_HHMMSS>.csv`)
| Column | Type | Description |
| :--- | :--- | :--- |
| `ExtractionId` | string (UUID) | Unique ID for the extraction run |
| `ExtractedAtUtc` | string (ISO-8601) | Timestamp of discovery |
| `SubscriptionId` | string | Azure Subscription GUID |
| `SubscriptionName` | string | Human-readable subscription name |
| `ResourceGroup` | string | Resource Group name |
| `ResourceName` | string | Resource name |
| `ResourceType` | string | Canonical type (`managed_disk`, `public_ip`, `nic`, `nsg`, `app_service_plan`, `empty_rg`, `snapshot`) |
| `ResourceId` | string | Full ARM Resource ID (`/subscriptions/...`) |
| `Location` | string | Azure region (e.g., `eastus`, `centralindia`) |
| `Details` | string | SKU, size GB, IP allocation, etc. |
| `ReasonUnused` | string | Why it was flagged (e.g., `diskState=Unattached`) |
| `Tags` | string (JSON) | Serialized resource tags |
| `HasLock` | boolean | `true` if covered by a Resource Group or Resource lock |
| `ExclusionReason` | string | Empty if eligible; otherwise e.g. `Tag:DoNotDelete=true` or `ResourceLock` |
| `ApprovalStatus` | string | Default: `PENDING`. Reviewer sets to `APPROVED` or `REJECTED` |
| `ApproverNotes` | string | Optional reviewer comment / ticket ID |

### 4.2 Audit Log Schema (`logs/deletion_audit_<YYYYMMDD_HHMMSS>.jsonl`)
Each processed `APPROVED` item appends one JSON line:
```json
{
  "execution_id": "e7b2c1a0-...",
  "timestamp_utc": "2026-12-05T17:30:00Z",
  "executed_by": "info@devopsinsiders.com",
  "mode": "EXECUTE",
  "subscription_id": "bc9d2c5e-f99f-4142-8f22-8f6dae37180d",
  "resource_id": "/subscriptions/.../disks/old-disk-01",
  "resource_type": "managed_disk",
  "pre_check": "STILL_UNUSED",
  "status": "SUCCESS",
  "error": null
}
```

---

## 5. Azure CLI Discovery Commands & Filters

All commands execute via `az_client.py` with `--subscription <sub_id> --output json`:

1. **Session & Subscription Verification**
   - `az account show --output json`
   - `az account list --query "[?state=='Enabled'].{id:id, name:name}" --output json`

2. **Resource Locks (Per Subscription)**
   - `az lock list --subscription <sub_id> --output json`
   - Used to build a lock lookup set (subscription-level, resource-group-level, and resource-level locks).

3. **Unattached Managed Disks**
   - `az disk list --subscription <sub_id> --query "[?diskState=='Unattached'].{id:id, name:name, rg:resourceGroup, location:location, sku:sku.name, sizeGb:diskSizeGb, tags:tags}" --output json`

4. **Unassociated Public IP Addresses**
   - `az network public-ip list --subscription <sub_id> --query "[?ipConfiguration==null].{id:id, name:name, rg:resourceGroup, location:location, sku:sku.name, ip:ipAddress, tags:tags}" --output json`

5. **Unattached Network Interfaces (NICs)**
   - `az network nic list --subscription <sub_id> --query "[?virtualMachine==null && privateEndpoint==null].{id:id, name:name, rg:resourceGroup, location:location, tags:tags}" --output json`

6. **Unused Network Security Groups (NSGs)**
   - `az network nsg list --subscription <sub_id> --query "[?length(networkInterfaces || \`[]\`)==\`0\` && length(subnets || \`[]\`)==\`0\`].{id:id, name:name, rg:resourceGroup, location:location, tags:tags}" --output json`

7. **Unused App Service Plans**
   - `az appservice plan list --subscription <sub_id> --query "[?numberOfSites==\`0\`].{id:id, name:name, rg:resourceGroup, location:location, sku:sku.name, tags:tags}" --output json`

8. **Empty Resource Groups**
   - `az group list --subscription <sub_id> --query "[].{id:id, name:name, location:location, tags:tags}" --output json`
   - For each RG, check `az resource list --subscription <sub_id> --resource-group <rg> --query "length(@)" --output tsv` equals `0`.

---

## 6. Resource State Machine & Deletion Order

### 6.1 Lifecycle State Machine

![Resource Lifecycle State Machine](./docs/diagrams/03-resource-lifecycle-state.png)

> *Source: [03-resource-lifecycle-state.mmd](./docs/diagrams/03-resource-lifecycle-state.mmd)*

### 6.2 Dependency-Safe Deletion Order

![Dependency-Safe Deletion Order](./docs/diagrams/04-dependency-deletion-order.png)

> *Source: [04-dependency-deletion-order.mmd](./docs/diagrams/04-dependency-deletion-order.mmd)*
To prevent Azure `InUse` or parent-child dependency errors, `delete_approved.py` sorts all `APPROVED` items by priority before execution:

1. `nic` → `az network nic delete --ids <ResourceId>`
2. `public_ip` → `az network public-ip delete --ids <ResourceId>`
3. `nsg` → `az network nsg delete --ids <ResourceId>`
4. `managed_disk` → `az disk delete --ids <ResourceId> --yes`
5. `snapshot` → `az snapshot delete --ids <ResourceId>`
6. `app_service_plan` → `az appservice plan delete --ids <ResourceId> --yes`
7. `empty_rg` → `az group delete --name <ResourceGroup> --subscription <SubscriptionId> --yes`

---

## 7. Pre-Delete Validation (TOCTOU Mitigation) & Error Handling

Before executing any delete command:
1. **Re-query Resource State**:
   - Fetch the resource via `az resource show --ids <ResourceId>` (or `az group show` for RGs).
   - If `ResourceNotFound` → mark `pre_check = NOT_FOUND`, `status = SKIPPED` (idempotent).
   - Re-evaluate the unused condition (e.g., confirm `diskState == 'Unattached'`, `ipConfiguration == null`, RG resource count `== 0`). If attached/populated → mark `pre_check = STATE_CHANGED`, `status = SKIPPED`.
2. **Re-check Locks**:
   - Confirm no `CanNotDelete` / `ReadOnly` lock was added since extraction.
3. **Circuit Breaker**:
   - Count total `APPROVED` rows; if count `> max_deletions_per_run`, abort before deleting anything unless `--force` is explicitly provided.
4. **Retries**:
   - Transient CLI/ARM errors (`429`, `503`, timeouts) retry up to `max_attempts` (3) with exponential backoff (`2s`, `4s`, `8s`).

---

## 8. CLI Interface Specification

### Phase 1: Extract Unused Resources
```powershell
python src/extract_unused.py --config config/config.json --output reports/unused_resources.csv
# Optional: target a specific subscription
python src/extract_unused.py --subscriptions bc9d2c5e-f99f-4142-8f22-8f6dae37180d
```

### Phase 2: Human Approval
Operator opens `reports/unused_resources.csv`, reviews `ReasonUnused` and `ExclusionReason`, and changes `ApprovalStatus` from `PENDING` to `APPROVED` (or `REJECTED`) for the desired rows.

### Phase 3: Validate (Dry-Run) & Execute Deletion
```powershell
# Default: Dry-Run (safe preview)
python src/delete_approved.py --report reports/unused_resources.csv

# Live Execution (deletes only APPROVED rows that pass pre-checks)
python src/delete_approved.py --report reports/unused_resources.csv --execute
```

---

## 9. Testing & Verification Plan
1. **Unit Tests (`pytest`)**:
   - Mock `subprocess.run` responses in `az_client.py` to test each resource filter, exclusion tag matching, lock detection, dependency sorting, circuit breaker, and TOCTOU skip logic.
2. **Dry-Run Verification**:
   - Run `extract_unused.py` against `corp-dev-01` using the active `az login` session and verify CSV/JSON output accuracy.
3. **Controlled End-to-End Smoke Test**:
   - Create a temporary unattached disk in `corp-dev-01` (e.g., `test-unused-disk-01`).
   - Run `extract_unused.py`, mark only `test-unused-disk-01` as `APPROVED`, run `delete_approved.py` (dry-run), then run with `--execute`, and verify the disk is deleted and logged in `logs/deletion_audit_*.jsonl`.
