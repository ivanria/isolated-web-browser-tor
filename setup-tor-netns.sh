#!/bin/bash

set -e

NS=chrome

HOST_IF=veth-host
NS_IF=veth-chrome

HOST_IP=10.200.1.1/24
NS_IP=10.200.1.2/24
IPT_HOST_IP=${HOST_IP/\/24/}

TOR_DNS=9053
TOR_SOCKS=9150
SOCAT_PORT=19150

cleanup()
{
    # Clear iptables rules
    if ip netns list | grep -q "$NS"; then
        ip netns exec "$NS" iptables -P OUTPUT ACCEPT 2>/dev/null || true
        ip netns exec "$NS" iptables -F 2>/dev/null || true
    fi

    ip netns del "$NS" 2>/dev/null || true
    ip link del "$HOST_IF" 2>/dev/null || true


    pkill -f "socat.*53" 2>/dev/null || true
    pkill -f "socat.*${SOCAT_PORT}" 2>/dev/null || true
    pkill -f "tun2socks.*tun0" 2>/dev/null || true
}

if [ "$1" = "cleanup" ]; then
    cleanup
    exit 0
fi

nc -z 127.0.0.1 9150 || {
    echo "Tor SOCKS unavailable"
    exit 1
}

cleanup

echo "[+] create namespace"

ip netns add "$NS"

echo "[+] create veth pair"

ip link add "$HOST_IF" type veth peer name "$NS_IF"

ip link set "$NS_IF" netns "$NS"

ip addr add "$HOST_IP" dev "$HOST_IF"
ip link set "$HOST_IF" up

ip netns exec "$NS" \
    ip addr add "$NS_IP" dev "$NS_IF"

ip netns exec "$NS" \
    ip link set "$NS_IF" up

ip netns exec "$NS" \
    ip link set lo up

echo "[+] export tor socks through socat"

socat \
    TCP-LISTEN:${SOCAT_PORT},fork,bind=10.200.1.1,reuseaddr \
    TCP:127.0.0.1:${TOR_SOCKS} &

socat \
    UDP-LISTEN:53,reuseaddr,fork,bind=10.200.1.1 \
    UDP:127.0.0.1:${TOR_DNS},shut-null &

sleep 1

echo "[+] create tun"

ip netns exec "$NS" \
    ip tuntap add mode tun dev tun0

ip netns exec "$NS" \
    ip link set tun0 up

echo "[+] route to socks gateway"

ip netns exec "$NS" \
    ip route add 10.200.1.1/32 dev "$NS_IF"

echo "[+] iptables rules"

ip netns exec "$NS" iptables -P OUTPUT DROP
ip netns exec "$NS" iptables -A OUTPUT -o lo -j ACCEPT
#ip netns exec "$NS" iptables -A OUTPUT -o veth-chrome -j ACCEPT
ip netns exec "$NS" iptables -A OUTPUT -o tun0 -j ACCEPT
ip netns exec "$NS" iptables -A OUTPUT -d "$IPT_HOST_IP" -p tcp --dport "$SOCAT_PORT" -j ACCEPT
ip netns exec "$NS" iptables -A OUTPUT -d "$IPT_HOST_IP" -p udp --dport 53 -j ACCEPT

echo "[+] disable ipv6"

ip netns exec "$NS" \
    sysctl -w net.ipv6.conf.all.disable_ipv6=1

ip netns exec "$NS" \
    sysctl -w net.ipv6.conf.default.disable_ipv6=1

echo "[+] start tun2socks"

ip netns exec "$NS" \
    tun2socks \
        --device tun://tun0 \
        --proxy socks5://10.200.1.1:${SOCAT_PORT} &

sleep 3

echo "[+] default route -> tun0"

ip netns exec "$NS" \
    ip route add default dev tun0

echo
echo "Namespace ready."
echo
echo "Start chrome manually:"
echo
echo "sudo ip netns exec chrome runuser -u ivan -- google-chrome"
echo
