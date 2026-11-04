# Reverse Proxy Observability Stack & Active Threat Mitigation

Edge reverse proxy stack combining **Nginx**, **Prometheus**, and **CrowdSec / nftables** to protect internal web services against automated scanners and credential-stuffing attacks while exporting live HTTP traffic metrics.

## Architecture

- **Reverse Proxy & Rate Limiting (`nginx/`):** Handles incoming traffic, enforces request rate limits (`5 req/s` on `/api/login` via `limit_req_zone`), and exposes internal telemetry on `:8080/stub_status`.
- **Metrics Pipeline (`prometheus/`):** `nginx-prometheus-exporter` scrapes live connection states and request rates for Prometheus indexing.
- **Kernel-Level Ban Enforcement (`crowdsec/` & `scripts/nft-bouncer-init.sh`):** Parses Nginx access/error logs to detect aggressive scanning or repeated `401/403/503` responses, dynamically pushing offending IPs into an `nftables` `prerouting` timeout set (`priority -150`) so packets are dropped before reaching Docker NAT.
- **Validation (`scripts/mock-brute-force.py`):** Python test script simulating burst login attempts to verify `HTTP 503` rate limiting and subsequent firewall packet drops.

## Usage

1. Initialize the `nftables` drop set on the host:
   `sudo ./scripts/nft-bouncer-init.sh`
2. Launch the Nginx and Prometheus stack:
   `docker compose up -d`
3. Test rate-limiting and ban triggers:
   `python3 scripts/mock-brute-force.py`
