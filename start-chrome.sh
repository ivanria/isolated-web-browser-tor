#!/bin/bash

set -x
set -e

function print_err() {
	declare local MSG="$@"
	echo "$MSG"
	zenity --error --text "$MSG"
}

if [ "$(id -u)" -eq 0 ]; then
    print_err "[!] Script must be started from a normal user account."
    exit 1
fi

ORIG_PATH="$PATH"

if ! sudo -A ip netns exec chrome true; then
    print_err "[!] Namespace chrome not found."
    exit 1
fi

# Check Tor inside namespace
TOR_CHECK=$(sudo -A ip netns exec chrome curl \
       --connect-timeout 5 --max-time 15 -s https://check.torproject.org/api/ip)
IS_TOR=$(echo "$TOR_CHECK" | jq -r '.IsTor')
TOR_IP=$(echo "$TOR_CHECK" | jq -r '.IP')

echo "[*] Tor IP: $TOR_IP"
echo "[*] Is Tor: $IS_TOR"

if [ "$IS_TOR" != "true" ]; then
    print_err "[!] Tor not available in namespace, aborting."
    exit 1
fi

echo "[*] Network isolation OK, starting Chrome..."

mkdir -p /tmp/chrome-tor
chown user_name:user_name /tmp/chrome-tor
chmod 700 /tmp/chrome-tor

sudo -E -A PATH="$ORIG_PATH" ip netns exec chrome \
    sudo -E -A -u user_name PATH="$ORIG_PATH" -- env \
    -u SUDO_COMMAND \
    -u SUDO_USER \
    -u SUDO_UID \
    -u SUDO_GID \
    -u SUDO_HOME \
    -u ORIG_PATH \
      /usr/bin/google-chrome-stable \
      --user-data-dir="${HOME}/.config/chrome-tor" \
      --disk-cache-dir="/tmp/chrome-tor" "$@" &

exit 0

