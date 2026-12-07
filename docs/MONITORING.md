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
| Site availability | `/api/products` called from Amsterdam, Dublin and Paris every 5 minutes | Availability | `availabilityResults` |
| VM CPU | Total CPU of the VM, measured by Azure | VM > Metrics | (platform metric) |
| VM CPU, memory, disk | Read inside the VM every minute by the Azure Monitor Agent | Log Analytics `log-brewflow` > Logs | `Perf` |

## Alerts

| Alert | Condition | Action |
| --- | --- | --- |
| `alert-brewflow-failed-requests` | More than 5 failed requests in 5 minutes | Email to `alert_email` |
| `alert-brewflow-site-down` | The availability test fails from at least 2 of the 3 locations | Email to `alert_email` |
| `alert-brewflow-vm-cpu` | VM CPU above 80% on average for 15 minutes | Email to `alert_email` |
| `alert-brewflow-vm-disk` | The VM disk (`/`) is more than 85% full | Email to `alert_email` |

Wrong passwords and unauthorized calls also count as failed requests.

The availability test works even when the app or the whole VM is down: Azure calls the site from outside, so it does not depend on the agent.

The VM's disk usage can only be read from inside the VM, so `infra/monitoring` installs the Azure Monitor Agent extension on the VM and a data collection rule (`dcr-brewflow-vm`) that sends CPU, memory and disk to `log-brewflow`. The agent signs in with the VM's managed identity, set in `infra/terraform` (an in-place change, the VM is not recreated). Apply `infra/terraform` before `infra/monitoring`; the CD pipeline already does them in this order.

Query the VM data under **Logs**:

```kusto
Perf
| where TimeGenerated > ago(1h)
| where CounterName in ("% Processor Time", "% Used Memory", "% Used Space")
| summarize avg(CounterValue) by CounterName, InstanceName, bin(TimeGenerated, 5m)
| render timechart
```

## Not monitored yet

- The frontend (pages and browser errors)
- The MySQL server (only the backend's queries are seen)
- The workbook below is created by hand, not by Terraform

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

## Generate test traffic

With the app running locally, this sends 200 requests. The `/api/users` calls fail with 401 on purpose.

```powershell
1..50 | ForEach-Object { curl.exe -s -o NUL http://localhost:3000/; curl.exe -s -o NUL http://localhost:3000/api/products; curl.exe -s -o NUL http://localhost:8081/api/products; curl.exe -s -o NUL http://localhost:8081/api/users; Start-Sleep -Milliseconds 300 }
```

Only calls that reach the backend are recorded. Wait 3 to 5 minutes before checking.

## Create a workbook

A workbook is a custom report with charts and tables.

1. In the [Azure portal](https://portal.azure.com), open `appi-brewflow`.
2. Under **Monitoring**, open **Workbooks**, then click **+ New**.
3. Click **Add**, **Add query**, paste a query below and click **Run Query**.
4. Click **Done Editing**. Repeat for each query.
5. Save it as `BrewFlow overview` in `rg-brewflow-monitoring`.

Requests over time, successful and failed:

```kusto
requests
| summarize count() by bin(timestamp, 5m), tostring(success)
| render timechart
```

Average response time per route:

```kusto
requests
| summarize avg_ms = avg(duration) by name
| order by avg_ms desc
```

Slowest database calls:

```kusto
dependencies
| summarize calls = count(), avg_ms = avg(duration) by name
| top 10 by avg_ms
```

## If you see no data

Set the time range to **Last hour**, then check:

```powershell
docker compose ps
```

```powershell
docker compose exec backend sh -c 'if [ -n "$APPLICATIONINSIGHTS_CONNECTION_STRING" ]; then echo True; else echo False; fi'
```

```powershell
docker compose logs backend | Select-String applicationinsights
```

If the second command prints `False`, check the line in the root `.env`, then run `docker compose up -d --build`.

## Enable on the VM

Do this after the code is merged and deployed. The agent uses extra memory, so check `free -h` on the VM first. Add the same line to the VM's `.env`, then run:

```bash
docker compose -f docker-compose.prod.yml up -d
```

## Costs and removal

Data beyond the free allowance is billed, and the alerts may have a small charge. The availability test is billed per run (3 locations every 5 minutes, a few euros a month), and the disk alert is a log alert, also billed monthly. The workspace stops accepting data after 0.15 GB in a day, and keeps data for 30 days.

To turn monitoring off, remove the line from `.env` and restart the app. To delete the Azure resources:

```powershell
terraform -chdir=infra/monitoring destroy
```
