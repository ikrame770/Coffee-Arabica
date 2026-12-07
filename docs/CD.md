# Continuous deployment: what we did and how it works

## Steps we took

| Task | What was done |
| --- | --- |
| CAD213-36 | Listed the secrets and where each one is stored ([SECRETS.md](SECRETS.md)). |
| CAD213-39 | The frontend calls the backend through the Nginx `/api` proxy. |
| CAD213-40 | Added `docker-compose.prod.yml`, which uses the Docker Hub images. |
| CAD213-41 | Created the Azure infrastructure with Terraform. Only SSH (22, key only) and the website (3000) are open. |
| CAD213-42 | Deployed the app manually on the VM ([DEPLOYMENT.md](DEPLOYMENT.md)). |
| CAD213-43 | Gave GitHub Actions its own SSH access to the VM. |
| CAD213-44 | Added the CD pipeline (`.github/workflows/cd.yml`). |

## Secure VM access (CAD213-43)

Run in PowerShell on your computer. Replace `<IP>` with the VM's public IP.

1. Create a key used only for deployment, with an empty passphrase:

   ```powershell
   ssh-keygen -t ed25519 -f "$HOME\.ssh\coffee_deploy" -C "github-deploy"
   ```

2. Add the public key to the VM. We used the Azure CLI, because logging in with the personal SSH key failed:

   ```powershell
   az vm user update -g rg-coffee-arabica -n vm-coffee-arabica -u azureuser --ssh-key-value "$HOME\.ssh\coffee_deploy.pub"
   ```

3. Test it. The command must print `azureuser`:

   ```powershell
   ssh -i "$HOME\.ssh\coffee_deploy" -o IdentitiesOnly=yes azureuser@<IP> whoami
   ```

4. Add the secrets in GitHub under **Settings > Secrets and variables > Actions**:

   | Secret | Value |
   | --- | --- |
   | `VM_HOST` | Public IP of the VM |
   | `VM_USER` | `azureuser` |
   | `VM_SSH_KEY` | Content of the private key `coffee_deploy` |
   | `VM_KNOWN_HOSTS` | Output of `ssh-keygen -F <IP>` (the VM's host key) |

Never commit the private key or paste it anywhere except the GitHub secret.

## What the CD pipeline does

```mermaid
flowchart LR
    merge[Merge into main] --> ci[CI: tests and security scan]
    ci --> publish[Publish images to Docker Hub]
    publish --> cd[CD: deploy to the VM]
    cd --> check[Check website and API]
```

It starts only when the CI pipeline succeeds for a push to `main`. Pull requests are not deployed. The app is deployed only if the CI job **Publish Docker images** succeeded: the `images` job reads that job's result through the GitHub API, and the deploy is skipped otherwise. Then it:

1. Checks out the commit that CI built.
2. Sets up SSH with the deployment key and the VM's host key.
3. Copies `docker-compose.prod.yml` to the VM.
4. Pulls the images tagged `sha-<commit>` and restarts the containers that changed.
5. Requests the website and `/api/products`, retrying for several minutes. The run fails if they do not respond.
6. Saves the deployed tag in `~/deployed_tag` on the VM: this is the last version that passed the check.

Only one deployment runs at a time.

## Automatic rollback

Before deploying, the pipeline reads which version is running: the tag in `~/deployed_tag`, or, before the first deployment that writes this file, the tag of the running `coffee-backend` container. It also keeps a copy of the current Compose file as `~/docker-compose.prod.previous.yml`.

If the deployment or the website/API check fails, the **Roll back to the previous version** job:

1. puts the previous Compose file back,
2. starts the previous images with `IMAGE_TAG=<previous tag>`,
3. checks again that the website and `/api/products` respond.

The run stays red even when the rollback works, so the broken version is still visible. `~/deployed_tag` is not changed, so it still names the working version.

The rollback does not run when there is no earlier version (first deployment), when the deploy failed before it could read the running version (for example the VM is off), or when Terraform failed (then nothing was deployed). It does not undo database changes. The app passwords stay in the `.env` file on the VM, and the database stays in its Docker volume.

## Check a deployment

In the GitHub **Actions** tab, open **CD pipeline**. A green check means the deployment passed.

## Limits

- The VM must be running, otherwise the deployment fails.
- The automatic rollback only goes back one version, to the last one that passed the check. To go back further, set `IMAGE_TAG` to an earlier version by hand ([DEPLOYMENT.md](DEPLOYMENT.md#update-to-a-new-version)). The next deployment replaces it.
- The website uses plain HTTP.
- If the VM is recreated, add the deployment key again and update `VM_HOST` and `VM_KNOWN_HOSTS`.
