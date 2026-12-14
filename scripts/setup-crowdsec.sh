#!/usr/bin/env bash
# Installs CrowdSec and the nftables bouncer on a Debian 12 host and wires them
# to the nginx container's logs. Safe to run more than once.
# Run from the repo root: sudo ./scripts/setup-crowdsec.sh
set -euo pipefail

BOUNCER_CONF=/etc/crowdsec/bouncers/crowdsec-firewall-bouncer.yaml

if [ "$(id -u)" -ne 0 ]; then
    echo "[!] run as root (sudo)" >&2
    exit 1
fi
if [ ! -f crowdsec/crowdsec-firewall-bouncer.yaml ]; then
    echo "[!] run this from the repo root" >&2
    exit 1
fi

if ! command -v cscli >/dev/null; then
    echo '[*] adding the CrowdSec apt repository...'
    curl -fsSL https://install.crowdsec.net | sh
fi
echo '[*] installing crowdsec and the nftables bouncer...'
apt-get install -y crowdsec crowdsec-firewall-bouncer-nftables >/dev/null

echo '[*] nginx parsers and scenarios...'
cscli collections install crowdsecurity/nginx

echo '[*] reading the nginx container logs from /var/log/nginx-proxy...'
mkdir -p /var/log/nginx-proxy
install -m 644 crowdsec/acquis-nginx-proxy.yaml /etc/crowdsec/acquis.d/nginx-proxy.yaml

# the table, set and drop rule the bouncer fills in set-only mode.
# prerouting at priority -150 runs before Docker's DNAT (-100), so a banned IP
# is dropped before it's forwarded to a container.
if nft list table ip crowdsec >/dev/null 2>&1; then
    echo '[*] nftables table crowdsec already exists, keeping it'
else
    echo '[*] creating the nftables table, set and prerouting drop rule...'
    nft -f - <<'NFT'
table ip crowdsec {
    set crowdsec-blacklists {
        type ipv4_addr
        flags timeout
    }
    chain crowdsec-chain {
        type filter hook prerouting priority -150; policy accept;
        ip saddr @crowdsec-blacklists counter drop
    }
}
NFT
fi

# keep the api key the package registered with the local API, swap the rest of
# the config for ours
key="$(awk '/^api_key:/ {print $2}' "$BOUNCER_CONF")"
if [ -z "$key" ] || [ "$key" = "__API_KEY__" ]; then
    key="$(cscli bouncers add "nft-bouncer-$(date +%s)" -o raw)"
fi
umask 077
sed "s|__API_KEY__|$key|" crowdsec/crowdsec-firewall-bouncer.yaml > "$BOUNCER_CONF"

systemctl restart crowdsec
systemctl restart crowdsec-firewall-bouncer
echo '[+] crowdsec and the bouncer are running'
cscli bouncers list
