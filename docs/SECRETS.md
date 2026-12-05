# Secrets structure (Azure deployment)

This document lists the secrets and settings needed to build and deploy Coffee-Arabica on Azure, and where each one is stored. It contains names only, never real values.

## GitHub Actions secrets: CI

| Name | Purpose | Owner | Status |
|---|---|---|---|
| `DOCKERHUB_USERNAME` | Docker Hub account name used by the pipeline to log in | Halima | In use |
| `DOCKERHUB_TOKEN` | Docker Hub access token used by the pipeline to log in and publish images | Halima | In use |

## GitHub Actions secrets: CD

| Name | Purpose | Owner | Status |
|---|---|---|---|
| `VM_HOST` | Public IP address of the Azure VM | ikrame | In use |
| `VM_USER` | Linux user the pipeline logs in as | ikrame | In use |
| `VM_SSH_KEY` | Private SSH key used only for deployment | ikrame | In use |
| `VM_KNOWN_HOSTS` | SSH host key of the VM, so the pipeline only connects to the real server | ikrame | Planned |

GitHub connects to the VM over SSH with a key used only for deployment (CAD213-43).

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