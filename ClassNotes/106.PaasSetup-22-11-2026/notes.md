# ☁️ PaaS Setup: Azure Database for PostgreSQL, App Service & NextOps 3-Tier Recap

> **Session Date:** 22-11-2026  
> **Session Context:** Comparing IaaS (VM-based) vs. PaaS (Azure Database for PostgreSQL Flexible Server & Azure App Service), understanding NextOps 3-tier deployment workflows, runtime isolation in App Service Plans, and how modern frontend frameworks compile into browser-executable assets.  
> **Reference Diagram:** [`diagram.pdf`](file:///c:/DevOpsInsiders/Batch18/azure-aws-gcp-devsecops-mlops-batch-18/ClassNotes/106.PaasSetup-22-11-2026/diagram.pdf)

---

## 1. NextOps 3-Tier Deployment Recap (IaaS Approach)

Before moving to PaaS, review how each tier of **NextOps** (`nextops-dashboard`, `nextops-query-service`, and PostgreSQL) is deployed on Virtual Machines:

```
+---------------------------------------------------------------------------------------------------+
|                                   NEXTOPS 3-TIER ARCHITECTURE                                     |
+-------------------------------+-----------------------------------+-------------------------------+
| Tier 1: Frontend              | Tier 2: Backend                   | Tier 3: Database              |
| Tech: ReactJS                 | Tech: Python (FastAPI / Uvicorn)  | Tech: PostgreSQL              |
| Repo: nextops-dashboard       | Repo: nextops-query-service       |                               |
+-------------------------------+-----------------------------------+-------------------------------+
| 1. SSH into Frontend VM       | 1. SSH into Backend VM            | 1. SSH into DB VM             |
| 2. Build code:                | 2. Install Python (e.g., 3.12)    | 2. Install PostgreSQL         |
|    npm install                | 3. Clone source code              | 3. Set Admin Password         |
|    npm run build              | 4. pip install -r requirements.txt| 4. Connect via pgAdmin        |
| 3. Install Nginx & copy       | 5. Generates __pycache__          | 5. Run .sql scripts           |
|    artifacts to /var/www/html | 6. Start API server:              | 6. Tables created             |
| 4. Access via Public IP       |    uvicorn main:app               |                               |
|    (e.g., 56.45.21.44)        |    --host 0.0.0.0 --port 8000     |                               |
|                               |    (e.g., 56.45.21.45)            |                               |
+-------------------------------+-----------------------------------+-------------------------------+
| Compute: Lower CPU & Memory   | Compute: Higher CPU & Memory      | PaaS Alternative:             |
|                               |                                   | Azure Database for PostgreSQL |
|                               |                                   | Flexible Server (run .sql)    |
+-------------------------------+-----------------------------------+-------------------------------+
```

---

## 2. IaaS (Virtual Machine) vs. PaaS (Managed Services)

### Full-Stack Responsibility in IaaS
On a Virtual Machine (IaaS), you are responsible for managing the entire stack from the OS upward:

```
+-----------------------------------+
|         Python Code               |  <-- Application Layer
+-----------------------------------+
|     Middleware / Runtime          |  <-- e.g., Python 3.12, Nginx
+-----------------------------------+
|          Ubuntu OS                |  <-- OS Patching & Security
+-----------------------------------+
|       Virtual Machine             |  <-- Azure VM (Managed by you)
+-----------------------------------+
|         Hypervisor                |  <-- Managed by Cloud Provider
+-----------------------------------+
|          Hardware                 |  <-- Managed by Cloud Provider
+-----------------------------------+
```

### Database PaaS: Azure Database for PostgreSQL Flexible Server
* In **IaaS**, you provision a VM, install PostgreSQL, configure `postgresql.conf` / `pg_hba.conf`, and manage OS updates.
* In **PaaS (PostgreSQL Flexible Server)**, Azure manages the hardware, OS, and PostgreSQL engine. You simply create databases (`Database1`, `Database2`, `Database3`), connect via pgAdmin/DBeaver, and execute your `.sql` scripts.

---

## 3. Compute PaaS: Azure App Service & App Service Plan

### Why App Service Solves Runtime Conflicts
Running multiple applications with different runtime versions (e.g., `Python 3.12` and `Python 3.16`) on a single VM creates dependency and version conflicts.

With **Azure App Service**, an **App Service Plan** provides the underlying compute (e.g., `8 GB RAM, 2 vCPU`), while each **Web App** runs in its own isolated runtime environment:

```
                +---------------------------------------+
                |     App Service Plan (8 GB, 2 vCPU)   |
                +---------------------------------------+
                   /                |                \
                  v                 v                 v
        +---------------+   +---------------+   +---------------+
        |   Webapp1     |   |   Webapp2     |   |   Webapp3     |
        | (Python 3.12) |   | (Python 3.16) |   | (Python 3.18) |
        +---------------+   +---------------+   +---------------+
```

* Multiple Web Apps can share the same App Service Plan billing/compute pool while maintaining completely separate runtime versions (`Python 3.12`, `Python 3.16`, `Python 3.18`).

---

## 4. How Frontend Frameworks Work: Source Code to Browser

Web browsers only understand **HTML, CSS, and JavaScript** (*"Browser = HTML, CSS, JS ko chalane wala software"*). They cannot directly execute React, Angular, Next.js, or TypeScript (`.tsx`/`.ts`) files.

```
+-------------------------+      npm install      +-------------------------+
| React / Angular / Next  |      npm run build    |  Static Build Artifacts |
| (e.g., 1-line Login     | --------------------> |  (250+ lines of         |
|  component in .ts/.tsx) |  (Node.js & npm)      |   HTML, CSS, JS)        |
+-------------------------+                       +-------------------------+
                                                               |
                                                               v
+-------------------------+      HTTP :80         +-------------------------+
|      User Browser       | <-------------------- |  Web Server (Nginx)     |
|  Executes HTML, CSS, JS |   12.21.54.56:80      |  Path: /var/www/html    |
+-------------------------+                       +-------------------------+
```

### Key Takeaways:
1. **`package.json` & `package-lock.json`:** Define project dependencies for `nextops-dashboard`.
2. **`npm install` & `npm run build`:** Transpile and bundle TypeScript/React source code (`src/`) into static `HTML, CSS, JS` artifacts.
3. **Nginx on Port 80:** Serves the compiled static files from `/var/www/html` to end users over HTTP.

---

## 📝 Homework

* **Task:** Deploy the **NextOps Frontend (`nextops-dashboard`)** on **Azure Web App (App Service)** instead of a Virtual Machine.
