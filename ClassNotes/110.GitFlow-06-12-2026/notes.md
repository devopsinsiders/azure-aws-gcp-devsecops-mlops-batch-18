# 🌿 GitFlow vs. Trunk-Based Branching, Multi-Environment CI/CD & Shift-Left DevSecOps

> **Session Date:** 06-12-2026  
> **Session Context:** End-to-end application CI/CD pipeline stages with SonarQube & Artifactory, Trunk-Based Development vs. GitFlow branching strategies, Frontend vs. Backend (`Java`/`.NET`) build philosophies, and Shift-Left DevSecOps security fundamentals.  
> **Reference Diagram:** [`diagram.pdf`](file:///c:/DevOpsInsiders/Batch18/azure-aws-gcp-devsecops-mlops-batch-18/ClassNotes/110.GitFlow-06-12-2026/diagram.pdf)

---

## 1. End-to-End Application CI/CD Pipeline Flow

A production-grade application pipeline validates code quality, stores versioned build artifacts, and promotes releases across environments with **Manual Approval** gates:

```
+---------------------------------------------------------------------------------------------------+
| APPLICATION CI/CD PIPELINE STAGES                                                                 |
+---------------------------------------------------------------------------------------------------+
|                                                                                                   |
|  [ Source Code ]                                                                                  |
|         |                                                                                         |
|         v                                                                                         |
|  [ Install Node & npm ] -> [ npm install ] -> [ npm run build ] -> [ SonarQube (Code Quality) ]   |
|                                                                           |                       |
|                                                                           v                       |
|                                                                   [ Push to Artifactory ]         |
|                                                                           |                       |
|         +-----------------------------------------------------------------+                       |
|         |                                                                                         |
|         v                                                                                         |
|  [ Deploy to Dev ]  --------->  Dev VM (56.54.23.56)                                              |
|         |                                                                                         |
|         v                                                                                         |
|  [ Manual Approval ]                                                                              |
|         |                                                                                         |
|         v                                                                                         |
|  [ Deploy to Preprod/QA ] --->  QA VM (87.89.54.23)  [ Testing Team validates release1.0 ]        |
|         |                                                                                         |
|         v                                                                                         |
|  [ Manual Approval ]                                                                              |
|         |                                                                                         |
|         v                                                                                         |
|  [ Deploy to Prod ] --------->  Prod VM (54.12.24.56) [ End Users ]                               |
+---------------------------------------------------------------------------------------------------+
```

### Key Pipeline Stages:
1. **Build & Quality (CI):** Install runtime (Node.js/npm), restore dependencies (`npm install`), compile (`npm run build`), run **SonarQube** static code analysis, and push artifacts to **Artifactory / Azure Artifacts**.
2. **Build Job vs. Deploy Job (Frontend):**
   - **Build Job:** `npm install` $\rightarrow$ `npm run build` $\rightarrow$ Upload `dist` to Artifacts.
   - **Deploy Job:** Download Artifacts $\rightarrow$ Copy `dist` to target VM at `/var/www/html`.
3. **Controlled Promotion (CD):** Deploy to **Dev**, wait for **Manual Approval**, deploy to **Preprod/QA** for Testing Team sign-off, wait for **Manual Approval**, and finally release to **Prod**.

---

## 2. Branching Strategies: Trunk-Based vs. GitFlow

### A. Trunk-Based Branching Strategy
A lightweight, fast-moving branching model ideal for continuous delivery and microservices:

```
  feature/1 --------(PR)--------+
                                |
                                v
  main (Long-Lived) ---------[ Trunk ]----------------------------------->
                                |               |               |
                                v               v               v
                          [dev-pipeline]  [qa-pipeline]  [prod-pipeline]
                                |               |               |
                                v               v               v
                              (Dev)           (QA)           (Prod)  [ Azure Cloud ]
```

* **Single Long-Lived Branch:** `main`.
* **Short-Lived Branches:** Developers create small `feature/*` branches and merge quickly into `main` via **Pull Requests (PRs)**.
* **Environment Pipelines:** `dev-pipeline`, `qa-pipeline`, and `prod-pipeline` promote code from `main` across environments.

---

### B. GitFlow Branching Strategy
A structured, release-oriented branching model suited for scheduled enterprise releases and multi-team parallel development:

```
+---------------------------------------------------------------------------------------------------+
| GITFLOW BRANCHING & PIPELINE MAPPING                                                              |
+---------------------------------------------------------------------------------------------------+
|                                                                                                   |
|  feature/accounts ---(PR)---+                                                                     |
|  feature/checkout ---(PR)---+                                                                     |
|                             v                                                                     |
|  develop (Long-Lived) ------+-------> [ dev-pipeline: SonarQube, Security Scan, Build ] -> Dev VM |
|                               |                                                                   |
|                               +---> release/1.0 / release/1.2 ---> [ qa-pipeline ] ------> QA VM  |
|                                           |                          (Testing Team)               |
|                                           | (PR after QA sign-off)                                |
|                                           v                                                       |
|  main / master (Long-Lived) --------------+----------------------> [ prod-pipeline ] ----> Prod VM|
|       |                                   ^                          (End Users)                  |
|       |                                   | (PR)                                                  |
|       +---> hotfix/1 ---------------------+  (Also back-merged to develop)                        |
+---------------------------------------------------------------------------------------------------+
```

### GitFlow Branch Breakdown:

| Branch Type | Lifespan | Branched From | Merged Into | Purpose & Pipeline Trigger |
| :--- | :--- | :--- | :--- | :--- |
| **`main` / `master`** | Long-Lived | — | — | Always holds production-ready code; triggers `prod-pipeline` to **Prod VM**. |
| **`develop`** | Long-Lived | `main` | — | Integration branch for upcoming features; triggers `dev-pipeline` (SonarQube, Security Scan, Build) to **Dev VM**. |
| **`feature/*`** | Short-Lived | `develop` | `develop` (via PR) | Isolated feature work (e.g., `feature/accounts`, `feature/checkout`). |
| **`release/*`** | Short-Lived | `develop` | `main` & `develop` | Stabilizing a release (e.g., `release/1.0`, `release/1.2`); triggers `qa-pipeline` to **QA VM** for Testing Team. |
| **`hotfix/*`** | Short-Lived | `main` | `main` & `develop` (via PR) | Emergency production bug fixes (e.g., `hotfix/1`) bypassing `develop`. |

---

## 3. Frontend vs. Backend Build Philosophy (Interview Key Point)

| Application Type | Build Strategy | Why? |
| :--- | :--- | :--- |
| **Frontend Code** *(React, Angular, Next.js)* | **Build per Environment** *(Har environment me build hota hai)* | Environment-specific configuration (API endpoints, public keys) is compiled/baked directly into the static `dist/` bundle at build time (`npm run build`). |
| **Backend Code** *(Java, .NET)* | **Build Once, Deploy to Multiple Environments** | Compiled binaries (`.jar`, `.war`, `.dll`) are environment-agnostic. The exact same artifact is promoted from Dev $\rightarrow$ QA $\rightarrow$ Prod while reading environment variables/Key Vault secrets at runtime. |

---

## 4. DevSecOps & Shift-Left Security

> **Shift-Left Principle:** Move code quality and security checks as early ("left") in the software development lifecycle as possible—during coding, PRs, and CI builds—rather than discovering vulnerabilities in production.

### Core Security Dimensions to Cover in Enterprise Systems:
1. **Code Quality & SAST:** **SonarQube** for bugs, code smells, coverage, and static security vulnerabilities.
2. **Secret Detection:** Preventing hardcoded API keys, passwords, and tokens (`Gitleaks`, `TruffleHog`).
3. **Dependency & Artifact Security (SCA):** Scanning `npm` / Maven / NuGet packages and storing trusted builds in **Artifactory**.
4. **Infrastructure & Network Security:** Hardened VMs, NSGs, Private Endpoints, Firewalls, and Key Vault.
5. **Identity & Access Control:** Least-privilege RBAC, MFA, Workload Identity Federation (WIF), and PR approvals.
6. **Pipeline & Supply-Chain Security:** Protected branches, mandatory PR reviewers, and Manual Approval gates before Production.

---

## 💡 Key Takeaways

1. **Choose the Right Branching Model:** Use **Trunk-Based Development** for rapid, continuous deployments and **GitFlow** when managing formal release cycles (`release/*`) and parallel hotfixes (`hotfix/*`).
2. **Know Your Build Model:** Remember why React/Angular frontends are built per environment while Java/.NET backends follow **Build Once, Deploy Everywhere**.
3. **Gate Production with Quality & Approvals:** Combine automated **SonarQube + Security Scans** in CI with **Manual Approvals** in CD before code reaches End Users.
