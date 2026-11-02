#!/usr/bin/env bash
set -euo pipefail

nft add table inet crowdsec 2>/dev/null || true
nft add set inet crowdsec blacklists { type ipv4_addr\; flags timeout\; }
nft add chain inet crowdsec prerouting { type filter hook prerouting priority -150\; }
nft add rule inet crowdsec prerouting ip saddr @blacklists counter drop
echo '[+] crowdsec nftables prerouting drop chain active'
