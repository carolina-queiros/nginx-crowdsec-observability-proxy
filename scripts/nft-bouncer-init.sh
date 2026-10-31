#!/usr/bin/env bash
set -e

nft add table inet crowdsec
nft add set inet crowdsec blacklists { type ipv4_addr\; flags timeout\; }
nft add chain inet crowdsec input { type filter hook input priority 0\; }
nft add rule inet crowdsec input ip saddr @blacklists drop
echo '[+] crowdsec nftables set initialized'
