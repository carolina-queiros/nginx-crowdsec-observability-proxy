# nginx-crowdsec-observability-proxy

[![ci](https://github.com/carolina-queiros/nginx-crowdsec-observability-proxy/actions/workflows/ci.yml/badge.svg)](https://github.com/carolina-queiros/nginx-crowdsec-observability-proxy/actions/workflows/ci.yml)

An nginx reverse proxy for my homelab with three layers in front of the app behind it:

- **rate limiting** in nginx on `/api/login` (5 req/s, burst 10, then `429`)
- **CrowdSec** reading the nginx logs and banning IPs that scan or attack, with the **nftables bouncer** dropping their packets before they get to Docker
- **Prometheus** collecting nginx metrics through `nginx-prometheus-exporter`

## What's in here

~~~
docker-compose.yml                      nginx, a demo app (traefik/whoami), the exporter and Prometheus
nginx/                                  nginx config: rate limit, proxy to the app, stub_status for the exporter
crowdsec/acquis-nginx-proxy.yaml        tells CrowdSec where the nginx logs are
crowdsec/crowdsec-firewall-bouncer.yaml bouncer config (nftables, set-only)
scripts/setup-crowdsec.sh               installs CrowdSec + bouncer on the host and wires everything up
scripts/mock-brute-force.py             sends a burst of logins to check the rate limit
prometheus/prometheus.yml               scrapes the exporter
~~~

CrowdSec and the bouncer run on the host, not in Docker. nginx writes its logs to `/var/log/nginx-proxy` on the host, and CrowdSec reads them from there.

**Why the drop is in `prerouting`.** Traffic to a port published by Docker gets DNAT'd and goes through the FORWARD chain, so a rule in INPUT never sees it (ufw doesn't either). The bouncer runs in *set-only* mode: it only adds and removes IPs in the `crowdsec-blacklists` set, and `setup-crowdsec.sh` creates the table, the set and a drop rule in a `prerouting` chain at priority -150, which runs before Docker's DNAT at -100. Bans have a timeout, so the IP comes out of the set on its own when the decision expires.

## How I tested it

On the same Debian 12 VM (UTM on my MacBook) I used for my other homelab projects, with requests coming from the Mac.

CrowdSec and the bouncer installed, the bouncer registered with the local API, and the set and drop rule in prerouting:

![crowdsec setup](docs/screenshots/01-crowdsec-setup.png)

The stack running, the demo app answering through nginx, and nginx writing its logs where CrowdSec reads them:

![stack up](docs/screenshots/02-stack-up.png)

30 logins from the Mac at about 20 per second. The first 15 go through (the burst of 10 plus what refills at 5/s), then mostly `429`, with one `200` getting through roughly every 200 ms:

![rate limit](docs/screenshots/03-rate-limit-429.png)

Fake scanner lines for `203.0.113.77` (a documentation IP) requesting `/.env`, `/.git/config`, `/.ssh/id_rsa` and so on, appended to the access log. CrowdSec raises `http-sensitive-files` and `http-probing`, bans the IP for 4 hours, and the bouncer puts it in the nftables set:

![crowdsec detects and bans](docs/screenshots/04-crowdsec-detects-and-bans.png)

To see a ban actually drop traffic, I banned my own Mac for one minute with `cscli decisions add --ip 192.168.64.1 --duration 1m` while it was requesting the proxy every 2 seconds. About a minute of no answer, then it comes back by itself:

![mac banned for a minute](docs/screenshots/05-mac-banned-for-1-minute.png)

Metrics: the exporter reading `stub_status`, Prometheus scraping it, and the request rate from the tests:

![prometheus metrics](docs/screenshots/06-prometheus-metrics.png)

## Things that went wrong

**CrowdSec wasn't actually there.** The first version of this repo described CrowdSec banning IPs, but `docker-compose.yml` had no CrowdSec and no bouncer. There was an `acquis.yaml` nothing used, and an nftables set nothing ever filled. Now CrowdSec and the official nftables bouncer are installed and configured by `setup-crowdsec.sh`.

**Other things that wouldn't have worked:** the exporter flag was `-nginx.scrape-uri` (exporter 1.x wants `--`), nginx proxied to a VM that doesn't exist in the test setup, port 443 was published with no TLS configured, the old nftables script added the drop rule again every time it ran, and the brute-force script targeted `localhost`, which CrowdSec never bans and which doesn't go through prerouting anyway.

**The bouncer got "access forbidden".** Debian's own `crowdsec-firewall-bouncer-nftables` package doesn't register itself with the local API (CrowdSec's packages do), so the key in its default config was never valid and the service kept restarting. The setup script now registers it with `cscli bouncers add` every time it runs.

**CrowdSec ignored the nginx logs.** The first time, the setup script restarted CrowdSec before `docker compose up`, so `/var/log/nginx-proxy/access.log` didn't exist yet. CrowdSec only picks up a file listed by name if it's there when it starts, so it silently skipped it. `cscli metrics` showed it wasn't in the acquisition list at all. The script now creates the log files first.

**My Mac can't trigger CrowdSec on its own.** CrowdSec whitelists private IP ranges by default, so the test attacks use a documentation IP written into the log, and the "real" block test uses a manual decision.

## Running it

On a Debian 12 host with Docker:

~~~bash
git clone https://github.com/carolina-queiros/nginx-crowdsec-observability-proxy.git
cd nginx-crowdsec-observability-proxy
sudo ./scripts/setup-crowdsec.sh
docker compose up -d          # or docker-compose on Debian's packaged v1
~~~

Then, from another machine:

~~~bash
python3 scripts/mock-brute-force.py http://<proxy-ip>/api/login
~~~

Useful commands on the host:

~~~bash
sudo cscli alerts list
sudo cscli decisions list
sudo cscli decisions delete --ip <ip>
sudo nft list set ip crowdsec crowdsec-blacklists
sudo cscli metrics
~~~

**Before relying on it, add your own IPs to a CrowdSec whitelist** if they aren't private, or one bad script can lock you out of the box, SSH included.

## Next steps

- [ ] TLS on 443 with a real certificate
- [ ] a Grafana dashboard on top of Prometheus
- [ ] a scenario of my own for repeated `429`s on `/api/login`, so a login brute force gets banned and not only slowed down
- [ ] IPv6: the bouncer and the set are IPv4 only right now
- [ ] run CrowdSec in Docker too, so the whole thing comes up with one command
