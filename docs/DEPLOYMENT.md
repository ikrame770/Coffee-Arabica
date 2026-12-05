# Deployment guide

How to deploy BrewFlow on the Azure VM. It contains no real secrets: never commit them.

For a first deployment, follow the [manual steps](#manual-deployment), then [set up automatic deployment](#set-up-automatic-deployment). See [ARCHITECTURE.md](ARCHITECTURE.md) for the Azure resources.

## Automatic deployment (CD)

`.github/workflows/cd.yml` runs after the CI pipeline succeeds for a push to `main`. It copies `docker-compose.prod.yml` to the VM, starts the images tagged with that commit and checks that the website and API respond. Pull requests are not deployed.

It needs the VM running, with its `.env` file already created (manual steps 1 to 4), and the setup below.

### Set up automatic deployment

Run these in PowerShell on your computer. Replace `<IP>` with the VM's public IP.

1. Create a key used only for deployment, with an empty passphrase:

   ```powershell
   ssh-keygen -t ed25519 -f "$HOME\.ssh\coffee_deploy" -C "github-deploy"
   ```

2. Add the public key to the VM:

   ```powershell
   az vm user update -g rg-coffee-arabica -n vm-coffee-arabica -u azureuser --ssh-key-value "$HOME\.ssh\coffee_deploy.pub"
   ```

3. Test it. The command must print `azureuser`:

   ```powershell
   ssh -i "$HOME\.ssh\coffee_deploy" -o IdentitiesOnly=yes azureuser@<IP> whoami
   ```

4. In GitHub, under **Settings > Secrets and variables > Actions**, add:

   | Secret | Value |
   | --- | --- |
   | `VM_HOST` | Public IP of the VM |
   | `VM_USER` | `azureuser` |
   | `VM_SSH_KEY` | Content of the private key file `coffee_deploy` |
   | `VM_KNOWN_HOSTS` | The VM's host key (command below) |

   ```powershell
   ssh-keygen -F <IP> | Set-Clipboard
   ```

Publishing the images also needs `DOCKERHUB_USERNAME` and `DOCKERHUB_TOKEN`. See [SECRETS.md](SECRETS.md). Never commit the private key.

If the VM is recreated, repeat steps 2 to 4 and update `VM_HOST` and `VM_KNOWN_HOSTS`.

### Check a deployment

In the GitHub **Actions** tab, open **CD pipeline**. A green check means the website and API responded.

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

## Monitoring

See the [monitoring guide](MONITORING.md).

## Roll back

There is no automatic rollback. To return to an earlier version, on the VM add this line to `.env`, using the full SHA of a commit on `main` whose images were published:

```
IMAGE_TAG=sha-<full commit SHA>
```

```bash
docker compose -f docker-compose.prod.yml pull
docker compose -f docker-compose.prod.yml up -d
```

Then repeat the checks in step 6. The next automatic deployment replaces this version, so also revert the faulty change on `main`. Remove the `IMAGE_TAG` line once the fix is deployed.

## Troubleshooting

If the **CD pipeline** run fails, open it and find the failed step:

| Failed step | Check |
| --- | --- |
| copy the Compose file | The VM is running, and `VM_HOST`, `VM_USER`, `VM_SSH_KEY` and `VM_KNOWN_HOSTS` are correct |
| pull images and restart the app | `.env` exists on the VM and has every required value |
| check that the website and API respond | The container logs (commands below) |

On the VM:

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
