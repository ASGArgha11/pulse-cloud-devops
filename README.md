# Pulse • a workshop poll
[![Pulse CI](https://github.com/ASGArgha11/pulse-cloud-devops/actions/workflows/ci-cd.yml/badge.svg)](https://github.com/ASGArgha11/pulse-cloud-devops/actions/workflows/ci-cd.yml)

A two-tier Flask and Redis application. Anyone can vote repeatedly. Do not use it for binding decisions.

## Run locally
Use Docker Compose v2. Run `docker compose up --build -d --wait` and visit http://127.0.0.1:8000. Vote and reload. Check /health and /metrics. To test persistence, run `docker compose down` then `docker compose up -d --wait` and compare /api/vote. Preserve the votes volume. For Python tests use a fresh Python 3.12 virtual environment and run `pip install -r requirements.txt fakeredis==2.42.1 ruff`, then `python -m unittest -v`.

## Task 2 • Service blueprint
```mermaid
flowchart TD
 browser[Browser] -->|HTTPS| nginx[Nginx]
 nginx -->|loopback| web[Gunicorn and Flask]
 web -->|atomic HINCRBY| db[(Private Redis)]
 db --> disk[AOF on persistent disk]
 disk --> backup[Encrypted off-host backup]
 db -->|timeout| error[503 and readiness failure]
 git[GitHub Actions] --> registry[GHCR revision]
 registry -->|operator release| web
 prom[Prometheus] -->|scrape| web
 grafana[Grafana] --> prom
```
Availability is non-5xx responses divided by valid API requests over 30 days. Include proxy failures from access logs and exclude malformed requests. Target 99.9%. At 100,000 valid requests the error budget is 100. A time-based equivalent is 43.2 minutes only with uniform traffic. Latency SLI is the fraction of API requests completing within 250 ms at the app. Target ≥95%. Page on one minute of lost readiness or a 10-minute sustained p95 breach. Freeze risky releases on budget exhaustion. See costs.csv for scenario assumptions in USD. Estimates are illustrative, not vendor quotes.

### Decisions
1. Start in a single nearby region such as Mumbai for Bangladesh traffic. Measure real latency before expanding. A single VM saves money but can fail completely.
2. Set a 24-hour recovery point and 2-hour recovery time objective. Export Redis snapshots nightly to encrypted independent storage, expire after seven days and restore into a disposable instance monthly. Record actual recovery times.
3. Use a restricted deployment identity, no API keys in source, and a read-only package token for private pulls. Redis has no published port. Isolate the host from untrusted workloads. Limit backup permissions to a dedicated prefix.
4. If a write times out, reload totals before retrying. There is no exactly-once delivery guarantee.

## Tasks 3–4 • Build and release
The non-root Alpine image uses a separate dependency stage. CI lints, tests, measures the image against 150 MB, and checks a vote after container recreation. On main, successful builds push a commit-tagged image to GHCR. Pull requests do not publish. Download build-evidence from Actions. Use the workflow page’s Create status badge option once the repository exists. No successful remote build is claimed here.

## Tasks 5–6 • Ubuntu VM runbook
Use an existing approved sandbox or a separately budgeted EC2 host with Docker Engine, Compose, Nginx, UFW and Certbot. Keep a recovery console open. Replace pulse.example.org throughout with a domain pointing at the VM. Do not publish monitoring or database ports.
1. Create an unprivileged operator using adduser. Install their SSH public key in ~/.ssh/authorized_keys with directory mode 700 and file mode 600 owned by that account. Confirm a second key-only login and working sudo before changing SSH. In /etc/ssh/sshd_config.d/00-pulse.conf set PasswordAuthentication no, KbdInteractiveAuthentication no, PubkeyAuthentication yes and PermitRootLogin no on separate lines. Run sudo sshd -t and inspect sudo sshd -T before sudo systemctl reload ssh. Test again in a new session.
2. Limit inbound TCP 22 to the operator IP in the security group and UFW. Allow 80 and 443 publicly. On a fresh VM run sudo ufw default deny incoming, sudo ufw allow from YOUR_ADMIN_IP to any port 22 proto tcp, sudo ufw allow 80/tcp, sudo ufw allow 443/tcp, then sudo ufw enable. Verify with sudo ufw status verbose. Keep Docker port mappings on loopback.
3. Check out the tested release. For a published image set IMAGE=ghcr.io/owner/repo:commit in .env and run docker compose pull web, then docker compose up -d --no-build --wait. Compose injects REDIS_URL. For a source build omit IMAGE and use --build instead. Confirm curl -fsS http://127.0.0.1:8000/health. Roll back by restoring the prior IMAGE and recreating web.
4. On a fresh host with port 80 available and Nginx stopped use sudo certbot certonly --standalone -d pulse.example.org. Install the customized nginx.conf under /etc/nginx/conf.d/pulse.conf. Run sudo nginx -t before starting Nginx. Switch renewal to the nginx authenticator with certbot reconfigure --cert-name pulse.example.org --nginx and test certbot renew --dry-run. Check HTTP redirect and HTTPS /health from outside.
5. Tunnel localhost ports 3000 and 9090 over SSH. Change the initial Grafana login immediately. The Pulse datasource uses Prometheus. Graph pulse_ready, sum(rate(pulse_requests_total[5m])) and histogram_quantile(0.95,sum by(le)(rate(pulse_seconds_bucket[5m]))). Test the alerts on a disposable stack by stopping db for two minutes and restoring it. Local rules require a notification receiver for real paging. Add an external HTTPS /health probe to detect loss of the VM itself.
6. Publish the live HTTPS address and link the successful workflow run here once verified. Retain only sanitized logs.

### Sandbox checks
The CI runner executes sandbox.sh against the running application. A temporary self-signed certificate is trusted only for the test request. The checks exercise TLS termination, redirect, cache header, readiness and denial of public metrics. SSH and UFW instructions describe a target VM and do not claim a provisioned host. See [Actions](https://github.com/ASGArgha11/pulse-cloud-devops/actions) for execution evidence.

### Free cloud demo
The optional render.yaml template defines one Docker web service and one private Key Value store. Both use the free plan. It injects REDIS_URL through a service reference and points the platform health check at /health. The hosted demo can sleep and its votes can disappear on database restart. Compose uses a persistent volume instead. No personal information is requested by the poll. The regional demo uses Singapore. Verify the public endpoint after deployment and check the service events for health failures. Prometheus and Grafana remain in the separate Compose stack.

### Single-service preview
Dockerfile.render runs Redis on loopback with a 32 MB memory limit and serves the Flask app on port 8000. This public sandbox has ephemeral votes. No external credentials or database ports are needed. Route health checks to /health. Use the regular Dockerfile and Compose for durable development and the monitoring stack. Do not rely on the preview for long-term storage.
