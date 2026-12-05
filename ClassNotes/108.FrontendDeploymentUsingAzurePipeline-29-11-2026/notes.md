# 🚀 Frontend Deployment Using Azure Pipelines (CI/CD for React JS)

> **Session Date:** 29-11-2026  
> **Session Context:** Automating the build and deployment of the `nextops-dashboard` (React JS) frontend onto an Azure VM using Azure Pipelines, covering manual-to-pipeline mapping, predefined agent directory variables, Azure Artifacts, SSH-based CD stages, and Manual Approval gates.  
> **Reference Diagram:** [`diagram.pdf`](file:///c:/DevOpsInsiders/Batch18/azure-aws-gcp-devsecops-mlops-batch-18/ClassNotes/108.FrontendDeploymentUsingAzurePipeline-29-11-2026/diagram.pdf)

---

## 1. Manual Deployment vs. Automated CI/CD Mapping

Before writing YAML, every DevOps engineer must understand the **manual workflow** and map each step cleanly into **Continuous Integration (CI)** and **Continuous Deployment (CD)** stages.

### Manual Deployment Steps (React JS):
1. **Git Clone Repo:** Pull `nextops-dashboard` source code from Azure Repos.
2. **Install Node.js:** Ensure Node.js & `npm` runtime are available on the build machine.
3. **Install Dependencies (`npm install`):** Downloads packages into `node_modules/`.
4. **Build Production Bundle (`npm run build`):** Compiles React code into static assets inside the `dist/` folder.
5. **Copy `dist` to Web Root:** Transfer `dist/` contents to `/var/www/html` on the target Nginx/Apache VM using `scp`:
   ```bash
   scp -r dist/* username@<frontend-vm-ip>:/var/www/html
   ```

### CI vs. CD Split:
* **CI Stage (Build Stage):** Steps 1 through 4 + publishing the `dist/` output to **Azure Artifacts**.
* **CD Stage (Deploy Stage):** Downloading `dist/` from **Azure Artifacts** and copying it via SSH to `/var/www/html` on target VMs (Dev $\rightarrow$ Approval $\rightarrow$ Prod).

---

## 2. End-to-End Pipeline Architecture

```
+---------------------------------------------------------------------------------------------------+
| AZURE DEVOPS CI/CD FLOW FOR NEXTOPS-DASHBOARD (REACT JS)                                          |
+---------------------------------------------------------------------------------------------------+
|                                                                                                   |
|  [ Azure Repo: nextops-dashboard ]                                                                |
|                 |                                                                                 |
|                 | (Trigger / Checkout)                                                            |
|                 v                                                                                 |
|  +---------------------------------------------------------------------------------------------+  |
|  | STAGE 1: BUILD STAGE (CI) - Self-Hosted Agent (indoria-agent / vistara-agent)               |  |
|  |   1. Git Clone -> $(Build.SourcesDirectory)/nextops-dashboard                               |  |
|  |   2. Install Node.js (if not present)                                                       |  |
|  |   3. cd $(Build.SourcesDirectory)/nextops-dashboard                                         |  |
|  |   4. npm install        (Generates node_modules/)                                           |  |
|  |   5. npm run build      (Generates dist/ production bundle)                                 |  |
|  |   6. Publish dist/      -> [ Azure Artifacts ]                                              |  |
|  +---------------------------------------------------------------------------------------------+  |
|                                                |                                                  |
|                                                v                                                  |
|  +---------------------------------------------------------------------------------------------+  |
|  | STAGE 2: DEPLOY TO DEV STAGE (CD)                                                           |  |
|  |   1. Download dist/ from Azure Artifacts                                                    |  |
|  |   2. Copy artifacts via SSH Service Connection -> /var/www/html (Dev VM in Frontend-Subnet) |  |
|  +---------------------------------------------------------------------------------------------+  |
|                                                |                                                  |
|                                                v                                                  |
|  +---------------------------------------------------------------------------------------------+  |
|  | MANUAL APPROVAL GATE (Environment Check)                                                    |  |
|  +---------------------------------------------------------------------------------------------+  |
|                                                |                                                  |
|                                                v                                                  |
|  +---------------------------------------------------------------------------------------------+  |
|  | STAGE 3: DEPLOY TO PROD STAGE (CD)                                                          |  |
|  |   1. Download dist/ from Azure Artifacts                                                    |  |
|  |   2. Copy artifacts via SSH Service Connection -> /var/www/html (Prod VM in Frontend-Subnet)|  |
|  +---------------------------------------------------------------------------------------------+  |
+---------------------------------------------------------------------------------------------------+
```

---

## 3. Agent Working Directories & Predefined Variables

When an Azure Pipeline agent (`indoria-agent` / `vistara-agent`) checks out a repository, it places the source files inside a predefined working directory:

* **`$(Build.SourcesDirectory)`** / **`$(System.DefaultWorkingDirectory)`**:
  - Example Windows Agent Path: `C:\vistara-agent\_work\39\s`
  - Example Linux Agent Path: `/home/agent/_work/1/s`
* **Project Subdirectory Path:**
  - When referencing the cloned project folder inside scripts, use:
    ```bash
    cd $(Build.SourcesDirectory)/nextops-dashboard
    ```

> 💡 **Important:** `Build.SourcesDirectory` and `System.DefaultWorkingDirectory` generally point to the same `.../s` directory during build jobs. Always verify your folder structure if checking out multiple repositories.

---

## 4. Target Infrastructure & Service Connections

```
+-----------------------------------------------------------------------------------+
| Azure Resource Group                                                              |
|                                                                                   |
|  +-----------------------------------------------------------------------------+  |
|  | Virtual Network (VNet)                                                      |  |
|  |                                                                             |  |
|  |   +---------------------------------------------------------------------+   |  |
|  |   | Frontend-Subnet                                                     |   |  |
|  |   |                                                                     |   |  |
|  |   |   +-------------------------------------------------------------+   |   |  |
|  |   |   | Frontend VM (Nginx Web Server)                              |   |   |  |
|  |   |   | Web Root: /var/www/html                                     |   |   |  |
|  |   |   +-----------------------------^-------------------------------+   |   |  |
|  |   +---------------------------------|-----------------------------------+   |  |
|  +-------------------------------------|---------------------------------------+  |
+----------------------------------------|------------------------------------------+
                                         |
                          SSH Service Connection (Port 22)
                                         |
                          [ Azure Pipeline CD Agent ]
```

* **Service Connection:** An **SSH Service Connection** (configured with VM IP, username, and SSH private key/password) allows the Azure Pipeline CD stage to securely transfer `dist/` files to the Frontend VM without hardcoding credentials in YAML.
* **Azure Artifacts:** Acts as the immutable handoff storage between the **CI Stage** and **CD Stages**, ensuring the exact same tested build artifact deployed to **Dev** is promoted to **Prod**.

---

## 5. Sample Multi-Stage Azure Pipeline (`azure-pipelines.yml`)

```yaml
trigger:
  branches:
    include:
      - main

pool:
  name: 'indoria-agent'

stages:
  # ==========================================
  # STAGE 1: CI - Build & Publish React App
  # ==========================================
  - stage: Build
    displayName: 'Build Stage (CI)'
    jobs:
      - job: BuildReactApp
        displayName: 'Build nextops-dashboard'
        steps:
          - task: NodeTool@0
            displayName: 'Install Node.js'
            inputs:
              versionSpec: '20.x'

          - script: |
              cd $(Build.SourcesDirectory)/nextops-dashboard
              npm install
              npm run build
            displayName: 'Install dependencies & Build dist'

          - task: PublishPipelineArtifact@1
            displayName: 'Publish dist to Azure Artifacts'
            inputs:
              targetPath: '$(Build.SourcesDirectory)/nextops-dashboard/dist'
              artifact: 'nextops-frontend-dist'
              publishLocation: 'pipeline'

  # ==========================================
  # STAGE 2: CD - Deploy to Dev Environment
  # ==========================================
  - stage: DeployDev
    displayName: 'Deploy to Dev Stage (CD)'
    dependsOn: Build
    jobs:
      - deployment: DeployToDevVM
        environment: 'dev-frontend'
        strategy:
          runOnce:
            deploy:
              steps:
                - task: DownloadPipelineArtifact@2
                  displayName: 'Download dist Artifact'
                  inputs:
                    artifactName: 'nextops-frontend-dist'
                    targetPath: '$(Pipeline.Workspace)/dist'

                - task: CopyFilesOverSSH@0
                  displayName: 'Copy dist to Dev VM (/var/www/html)'
                  inputs:
                    sshEndpoint: 'dev-frontend-ssh-connection'
                    sourceFolder: '$(Pipeline.Workspace)/dist'
                    contents: '**'
                    targetFolder: '/var/www/html'
                    cleanTargetFolder: true

  # ==========================================
  # STAGE 3: CD - Deploy to Prod (With Approval)
  # ==========================================
  - stage: DeployProd
    displayName: 'Deploy to Prod Stage (CD)'
    dependsOn: DeployDev
    jobs:
      - deployment: DeployToProdVM
        environment: 'prod-frontend' # Configure Manual Approval check on this Environment in Azure DevOps
        strategy:
          runOnce:
            deploy:
              steps:
                - task: DownloadPipelineArtifact@2
                  displayName: 'Download dist Artifact'
                  inputs:
                    artifactName: 'nextops-frontend-dist'
                    targetPath: '$(Pipeline.Workspace)/dist'

                - task: CopyFilesOverSSH@0
                  displayName: 'Copy dist to Prod VM (/var/www/html)'
                  inputs:
                    sshEndpoint: 'prod-frontend-ssh-connection'
                    sourceFolder: '$(Pipeline.Workspace)/dist'
                    contents: '**'
                    targetFolder: '/var/www/html'
                    cleanTargetFolder: true
```

---

## 💡 Key Takeaways

1. **Build Once, Deploy Everywhere:** Never run `npm install` and `npm run build` separately in Dev and Prod stages. Build once in CI, publish `dist/` to Azure Artifacts, and promote that identical artifact across environments.
2. **Exclude `node_modules` from Artifacts:** Only publish the compiled `dist/` folder—not `node_modules/`—to keep deployments fast and lightweight.
3. **Production Safety:** Use **Azure DevOps Environments** (`prod-frontend`) with **Manual Approval** gates so production deployments pause until an authorized approver signs off.
