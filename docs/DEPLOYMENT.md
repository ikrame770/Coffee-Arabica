# Deployment guide

How to deploy Coffee-Arabica on the Azure VM. It contains no real secrets: never commit them.

## Automatic deployment (CD)

`.github/workflows/cd.yml` runs after the CI pipeline succeeds on `main`. It copies `docker-compose.prod.yml` to the VM, starts the images tagged with that commit and checks that the website and API respond.

It needs:

- the VM running, with its `.env` file already created (manual steps 1 to 4 below)
- the GitHub secrets `VM_HOST`, `VM_USER`, `VM_SSH_KEY` and `VM_KNOWN_HOSTS` (see [SECRETS.md](SECRETS.md))

Get the value of `VM_KNOWN_HOSTS` from a computer that has already connected to the VM:

```powershell
ssh-keygen -F <IP> | Set-Clipboard
```

If the VM is recreated, add the deployment public key to it again and update `VM_HOST` and `VM_KNOWN_HOSTS`.

## Manual deployment

Commands are for PowerShell on your computer unless a step says "on the VM". Replace `<IP>` with the VM's public IP.

### Before you start

- The [Azure account setup](AZURE_ACCOUNT_SETUP.md) is done and `infra/terraform/terraform.tfvars` is filled in (see the [Terraform README](../infra/terraform/README.md)).
- The code to deploy is merged into `main`, and the **Publish Docker images** job has passed.

### 1. Create the VM

From the project root:

```powershell
az login
terraform -chdir=infra/terraform init
terraform -chdir=infra/terraform apply
```

Read the plan before typing `yes`. Note the `public_ip`, `ssh_command` and `frontend_url` outputs.

### 2. Copy the Compose file to the VM

```powershell
scp docker-compose.prod.yml azureuser@<IP>:~/
```

### 3. Connect and check Docker

```powershell
ssh azureuser@<IP>
```

On the VM:

```bash
cloud-init status --wait
docker compose version
```

The first command waits until the VM has finished installing Docker. If `docker` then reports "permission denied", log out and connect again.

### 4. Create the `.env` file (on the VM)

```bash
nano .env
```

```
DB_ROOT_PASSWORD=
DB_PASSWORD=
ADMIN_USERNAME=
ADMIN_PASSWORD=
ADMIN_EMAIL=
```

Fill in your own values, save, then restrict access to the file:

```bash
chmod 600 .env
```

- Use strong, different passwords. Avoid `$`, `#`, quotes and spaces.
- Set the database passwords before the first start. MySQL stores them in its volume, so editing `.env` later does not change them.
- `DB_NAME` and `DB_USERNAME` are optional (defaults: `coffee_db`, `coffee_user`). Do not set `DB_USERNAME` to `root`.

See [SECRETS.md](SECRETS.md) for the list of secrets.

### 5. Start the app (on the VM)

```bash
docker compose -f docker-compose.prod.yml up -d
docker compose -f docker-compose.prod.yml ps
```

### 6. Verify

Open `http://<IP>:3000` and check that:

- the menu shows
- an order can be placed
- the administrator can log in

## Update to a new version

After the new images are published, on the VM:

```bash
docker compose -f docker-compose.prod.yml pull
docker compose -f docker-compose.prod.yml up -d
```

If `docker-compose.prod.yml` changed, copy it again first (step 2).

To run a specific version, add `IMAGE_TAG=sha-<full commit SHA>` to `.env`, then run the two commands above.

## Troubleshooting (on the VM)

```bash
docker compose -f docker-compose.prod.yml ps
docker compose -f docker-compose.prod.yml logs backend --tail 50
```

The VM is small, so the first start can take a few minutes.

## Stop or remove

Stop the VM between work sessions, and start it again:

```powershell
az vm deallocate -g rg-coffee-arabica -n vm-coffee-arabica
az vm start -g rg-coffee-arabica -n vm-coffee-arabica
```

The disk and public IP can still be billed while the VM is stopped.

To remove everything, **including the database and its data**:

```powershell
terraform -chdir=infra/terraform destroy
```
