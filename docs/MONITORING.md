# Monitoring guide

BrewFlow uses Azure Monitor. The backend sends its data to Application Insights, which stores it in a Log Analytics workspace. Monitoring is on only when `APPLICATIONINSIGHTS_CONNECTION_STRING` is set.

## What is monitored

| Item | What you see | Portal (`appi-brewflow`) | Log table |
| --- | --- | --- | --- |
| API requests | URL, count, duration, status code | Performance | `requests` |
| Failed requests | Responses with status 400 or higher | Failures | `requests` |
| Database calls | SQL queries and their duration | Application map, Performance > Dependencies | `dependencies` |
| Exceptions | Java errors with stack trace | Failures | `exceptions` |
| Application logs | Backend log messages (INFO and higher) | Logs | `traces` |
| Java process | CPU and memory | Metrics, Logs | `performanceCounters`, `customMetrics` |
| Live activity | Requests and errors in near real time | Live metrics | not stored |

## Alert

| Alert | Condition | Action |
| --- | --- | --- |
| `alert-brewflow-failed-requests` | More than 5 failed requests in 5 minutes | Email to `alert_email` |

Wrong passwords and unauthorized calls also count as failed requests.

## Not monitored yet

- The frontend (pages and browser errors)
- The VM itself (disk, total CPU and memory)
- The MySQL server (only the backend's queries are seen)
- Site availability: if the app or VM is down, no alert is sent
- There is no custom dashboard

## Set up

You need `az login` done and Docker Desktop running. Run these in PowerShell from the project root.

1. Create the settings file, then fill in `subscription_id` and `alert_email`:

   ```powershell
   Copy-Item infra/monitoring/terraform.tfvars.example infra/monitoring/terraform.tfvars
   ```

2. Create the Azure resources. Read the plan before typing `yes`:

   ```powershell
   terraform -chdir=infra/monitoring init
   terraform -chdir=infra/monitoring apply
   ```

3. Get the connection string:

   ```powershell
   terraform -chdir=infra/monitoring output -raw connection_string
   ```

4. Add it to the `.env` file in the project root. Never commit it:

   ```
   APPLICATIONINSIGHTS_CONNECTION_STRING=<connection string>
   ```

## Test on your computer

1. Start the app:

   ```powershell
   docker compose up -d --build
   ```

2. Check that the agent started (look for lines mentioning `applicationinsights`):

   ```powershell
   docker compose logs backend | Select-String applicationinsights
   ```

3. Open `http://localhost:3000`, browse the menu and place an order.
4. Create failed requests to trigger the alert:

   ```powershell
   1..10 | ForEach-Object { curl.exe -s -o NUL -w "%{http_code} " http://localhost:8081/api/users }
   ```

   It should print `401` ten times.

5. Wait about 5 minutes. In the Azure portal, open `appi-brewflow`, then check **Live metrics**, **Performance** and **Failures**. Check your email for the alert.

You can also run this under **Logs**:

```kusto
requests
| where timestamp > ago(30m)
| summarize total = count(), failed = countif(success == false), avg_ms = avg(duration) by name
```

## Enable on the VM

Do this after the code is merged and deployed. The agent uses extra memory, so check `free -h` on the VM first. Add the same line to the VM's `.env`, then run:

```bash
docker compose -f docker-compose.prod.yml up -d
```

## Costs and removal

Data beyond the free allowance is billed, and the alert may have a small charge. The workspace stops accepting data after 0.15 GB in a day, and keeps data for 30 days.

To turn monitoring off, remove the line from `.env` and restart the app. To delete the Azure resources:

```powershell
terraform -chdir=infra/monitoring destroy
```
