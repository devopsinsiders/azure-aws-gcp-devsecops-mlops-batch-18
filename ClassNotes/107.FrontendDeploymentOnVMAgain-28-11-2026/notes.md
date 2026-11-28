# 🌐 Frontend Deployment on Azure VM (Build, SCP/WinSCP & Nginx)

> **Session Date:** 28-11-2026  
> **Session Context:** End-to-end manual build and deployment of the `nextops-dashboard` React/TypeScript frontend onto an Azure Linux VM using Node.js (`npm install`, `npm run build`), `scp` / WinSCP, and Nginx, along with engineering mindset principles.  
> **Reference Diagram:** [`diagram.pdf`](file:///c:/DevOpsInsiders/Batch18/azure-aws-gcp-devsecops-mlops-batch-18/ClassNotes/107.FrontendDeploymentOnVMAgain-28-11-2026/diagram.pdf)

---

## 1. Engineering Mindset & Daily Habits

Before diving into the technical walkthrough, keep these core growth principles in mind:

* **Surround Yourself with Growth:** If you are not seeing results in your current circle, change your environment and connect with people who push you to grow.
* **Action Over Theory:** Nothing works unless you practice hands-on (*"Bina kare hue hoga nahiii..."*). Even if you only have one Resource Group, practice deploying and re-deploying on it repeatedly.
* **Balance Work & Challenges:** Learn to balance real-life problems alongside your daily technical work.
* **Keep a Daily Diary:** Write down what you learned, built, and debugged every day.

---

## 2. Infrastructure & Deployment Overview

Assuming the Azure infrastructure is already provisioned (**Resource Group** → **Virtual Network** → **Frontend-Subnet** → **Ubuntu VM**, e.g., Public IP `20.219.55.223`), frontend code can be deployed **manually** (to master the fundamentals) or **via a CI/CD pipeline**.

### High-Level Build & Deploy Pipeline

```
+-----------------------+     Build (Node.js)     +-------------------+     Deploy (SCP/WinSCP)     +------------------------+
|  Source Code (.tsx)   | ----------------------> |  HTML, CSS, JS    | --------------------------> |  Nginx Web Server      |
|  (nextops-dashboard)  |  npm install            |  Artifacts        |   Copy to /var/www/html     |  http://20.219.55.223  |
|                       |  npm run build          |  (dist/ folder)   |                             |  (Port 80)             |
+-----------------------+                         +-------------------+                             +------------------------+
```

---

## 3. The 8-Step Frontend Build & Deployment Checklist

Follow this exact sequence when deploying any frontend application:

1. **Read `README.md` First:** Always read the repository's `README.md` before running commands to understand build instructions, required Node versions, and environment variables.
2. **Understand Application Dependencies:** Every application requires its dependencies to be installed before it can run or build.
3. **Identify the Dependency Manifest File:** Different tech stacks use different dependency files:

   | Tech Stack | Dependency Manifest File |
   | :--- | :--- |
   | **React / Node.js** | `package.json` |
   | **.NET** | `.csproj` |
   | **Python** | `requirements.txt` |
   | **Java** | `pom.xml` |

4. **Install Dependencies (`npm install`):** Reads `package.json` and installs all required libraries listed by the developer.
5. **Understand `node_modules/`:** Running `npm install` downloads all packages from the npm registry and stores them inside the `node_modules` folder.
6. **Build Deployable Artifacts (`npm run build`):** Compiles React/TypeScript (`.tsx`) code into static, browser-ready `HTML, CSS, JS` artifacts inside the `dist/` folder.
7. **Prepare the Target VM:** Provision or access the Azure Linux VM via SSH and install **Nginx**:
   ```bash
   sudo apt update
   sudo apt install nginx -y
   sudo systemctl status nginx
   ```
8. **Transfer Artifacts & Serve:** Copy the contents of the `dist/` folder from your local machine to `/var/www/html` on the remote VM using **SCP** (CLI) or **WinSCP** (GUI):
   ```bash
   # Example SCP command from local machine
   scp -r dist/* azureuser@20.219.55.223:/var/www/html/
   ```
   *(If permission denied on `/var/www/html`, copy to `/tmp` or `~/` first, then move with `sudo mv` on the VM.)*

---

## 4. Local-to-Cloud Architecture Flow

```
+----------------------------------+         WinSCP / SCP         +----------------------------------+
| Local Machine (Node.js)          | ---------------------------> | Azure VM (Frontend-Subnet)       |
|                                  |                              | Public IP: 20.219.55.223         |
|  nextops-dashboard/              |                              |                                  |
|   ├── src/ (.tsx)                |                              |  Nginx (/var/www/html)           |
|   ├── package.json               |                              |   └── HTML, CSS, JS artifacts    |
|   └── dist/ (HTML, CSS, JS)      |                              +----------------------------------+
+----------------------------------+                                               |
                                                                                   | HTTP (Port 80)
                                                                                   v
                                                                  +----------------------------------+
                                                                  | User Browser                     |
                                                                  | http://20.219.55.223             |
                                                                  | Renders HTML, CSS, JS artifacts  |
                                                                  +----------------------------------+
```
