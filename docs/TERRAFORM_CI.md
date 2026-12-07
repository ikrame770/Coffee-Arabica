# Automated Terraform

The CD pipeline (`.github/workflows/cd.yml`) runs Terraform before it deploys the app:

1. **`terraform` job:** `terraform apply` for `infra/terraform` (VM, network, firewall) and for `infra/monitoring` (Application Insights, alerts). **Each folder is applied only when the push changed files in that folder**, so a monitoring change never touches the VM, and the other way round. When both changed, `infra/terraform` is applied first. If neither changed, the job only reads the VM address for the deploy.
2. **`deploy` job:** waits until the VM accepts SSH, then pulls the images and restarts the app. The VM address comes from the Terraform output `public_ip`, so there is no `VM_HOST` secret any more.

Terraform keeps a state file that records what it has already created. It is stored in an Azure Storage container, so your computer and GitHub use the same state.

## One-time setup

You need `az login` done. Run this from the project root:

```powershell
./scripts/setup-tfstate.ps1
```

It creates the storage account for the state and a service principal (the Azure account GitHub logs in with), then prints the values to add in GitHub.

### 1. Add the values in GitHub (Settings > Secrets and variables > Actions)

| Type | Name | Value |
| --- | --- | --- |
| Variable | `TFSTATE_STORAGE_ACCOUNT` | Printed by the script |
| Variable | `AZURE_SUBSCRIPTION_ID` | Printed by the script |
| Variable | `AZURE_TENANT_ID` | Printed by the script |
| Variable | `AZURE_CLIENT_ID` | Printed by the script |
| Secret | `AZURE_CLIENT_SECRET` | Printed by the script |
| Variable | `SSH_PUBLIC_KEY` | Content of the deployment **public** key (`.pub` file) |
| Variable | `SSH_ALLOWED_CIDR` | `*` (GitHub runners have no fixed IP) |
| Variable | `ALERT_EMAIL` | Address that receives the alerts |
| Variable (optional) | `VM_LOCATION` | Region of the VM. Defaults to `swedencentral` if not set |
| Variable (optional) | `VM_SIZE` | Size of the VM. Defaults to `Standard_D2ls_v5` if not set |

`terraform.tfvars` is git-ignored, so GitHub never sees it. Every value you set there that differs from the default in `variables.tf` must also exist as a GitHub variable (or a fallback in `cd.yml`), otherwise the plan will want to change or recreate the resource.

`VM_USER`, `VM_SSH_KEY` and `VM_KNOWN_HOSTS` stay as they are. `VM_HOST` can be deleted.

### 2. Move your existing local state to Azure

If you already ran `terraform apply` on your computer, the state file is on your disk. Move it once, in each folder, so GitHub does not try to create everything again:

```powershell
terraform -chdir=infra/terraform init -migrate-state -backend-config="storage_account_name=<TFSTATE_STORAGE_ACCOUNT>"
terraform -chdir=infra/monitoring init -migrate-state -backend-config="storage_account_name=<TFSTATE_STORAGE_ACCOUNT>"
```

Answer `yes` when Terraform asks to copy the state. Then check that nothing would change:

```powershell
terraform -chdir=infra/terraform plan
terraform -chdir=infra/monitoring plan
```

Both must say `No changes`. If a plan wants to create resources that already exist, stop and do not merge to `main`.

If you never applied anything yet, skip the migration: the first pipeline run creates everything.

## Using Terraform on your computer afterwards

Add the `-backend-config` flag whenever you run `init`:

```powershell
terraform -chdir=infra/terraform init -backend-config="storage_account_name=<TFSTATE_STORAGE_ACCOUNT>"
```

## Things to know

- A merge to `main` that changes `infra/terraform/` or `infra/monitoring/` applies that folder. Review those changes carefully in the pull request.
- The check compares the pushed commit with its first parent. This is right for merged pull requests. If you push several plain commits to `main` at once, only the last commit is checked.
- If you change something in Azure by hand or need to force an apply, run `terraform apply` on your computer (see above).
- If Terraform recreates the VM, its SSH host key changes and the `VM_KNOWN_HOSTS` secret must be updated, otherwise the deploy fails on the SSH check.
  Get the new value with `ssh-keyscan -t ed25519 <VM IP>` and paste the output into the secret. A recreated VM also loses everything stored on it, such as the MySQL data.
- `cloud-init.yaml` changes are ignored on an existing VM (`ignore_changes = [custom_data]`). To apply one, replace the VM on purpose: `terraform apply -replace=azurerm_linux_virtual_machine.vm`.
- The service principal has the Contributor role on the subscription. Delete it with `az ad sp delete` when the project ends.
- The state container may hold sensitive values (such as the Application Insights connection string). Do not share access to it.
