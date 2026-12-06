# Secrets structure (Azure deployment)

This document lists the secrets and settings needed to build and deploy BrewFlow on Azure, and where each one is stored. It contains names only, never real values.

## GitHub Actions secrets: CI

| Name | Purpose | Owner | Status |
|---|---|---|---|
| `DOCKERHUB_USERNAME` | Docker Hub account name used by the pipeline to log in | Halima | In use |
| `DOCKERHUB_TOKEN` | Docker Hub access token used by the pipeline to log in and publish images | Halima | In use |

## GitHub Actions secrets: CD

| Name | Purpose | Owner | Status |
|---|---|---|---|
| `VM_USER` | Linux user the pipeline logs in as | ikrame | In use |
| `VM_SSH_KEY` | Private SSH key used only for deployment | ikrame | In use |
| `VM_KNOWN_HOSTS` | SSH host key of the VM, so the pipeline only connects to the real server | ikrame | In use |

GitHub connects to the VM over SSH with a key used only for deployment (CAD213-43). The VM's IP address is no longer a secret: the pipeline reads it from Terraform.

## GitHub Actions settings: Terraform (CD)

See [TERRAFORM_CI.md](TERRAFORM_CI.md) for how to create and fill these.

| Name | Type | Purpose |
|---|---|---|
| `AZURE_CLIENT_SECRET` | Secret | Password of the service principal GitHub uses to log in to Azure |
| `AZURE_CLIENT_ID` | Variable | Service principal ID |
| `AZURE_TENANT_ID` | Variable | Azure tenant ID |
| `AZURE_SUBSCRIPTION_ID` | Variable | Azure subscription ID |
| `TFSTATE_STORAGE_ACCOUNT` | Variable | Storage account that holds the Terraform state |
| `SSH_PUBLIC_KEY` | Variable | Public key installed on the VM (public, not a secret) |
| `SSH_ALLOWED_CIDR` | Variable | Who may SSH to the VM (`*`, key-only login) |
| `ALERT_EMAIL` | Variable | Receives the monitoring alerts |

## App settings in the VM's .env file

| Name | Purpose | Owner | Status |
|---|---|---|---|
| `DB_ROOT_PASSWORD` | Password for the MySQL root account | Oumayma/Safae | Planned |
| `DB_USERNAME` | MySQL account the backend uses | Oumayma/Safae | Planned |
| `DB_PASSWORD` | Password for that MySQL account | Oumayma/Safae | Planned |
| `ADMIN_USERNAME` | Username of the app's first administrator | Oumayma/Safae | Planned |
| `ADMIN_PASSWORD` | Password of the app's first administrator | Oumayma/Safae | Planned |
| `ADMIN_EMAIL` | Email of the app's first administrator | Oumayma/Safae | Planned |
| `APPLICATIONINSIGHTS_CONNECTION_STRING` | Tells the monitoring agent where to send its data | Oumayma/Safae | Planned |

## Safety rules
- Never put real values in Git, screenshots or chat messages.
- Use a separate SSH key for deployment, not a personal one.
- Never commit `.env` or `terraform.tfvars` files. Only commit example files with placeholder values.
- If a secret leaks, replace it right away and disable the old one. Deleting it from a file is not enough.