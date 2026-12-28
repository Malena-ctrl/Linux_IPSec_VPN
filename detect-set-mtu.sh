#!/usr/bin/env bash
# linux_mtu_guard.sh
# Linux-only MTU & fragmentation probe that sets the interface MTU directly
# only when fragmentation/reassembly fails and a smaller DF-safe MTU is found.

set -euo pipefail

# Default ICMP payload size used to test whether unfragmented/reassembled
# oversized packets pass through the path (1600 bytes > standard 1500 MTU).
FRAG_TEST_PAYLOAD="${FRAG_TEST_PAYLOAD:-1600}"

# ---------------------------------------------------------------------------
# 1. Detect available Linux network interfaces (excluding loopback)
# ---------------------------------------------------------------------------
mapfile -t ALL_IFACES < <(
  ip -o link show | awk -F': ' '$2 !~ /^lo/ {print $2}' | cut -d'@' -f1
)

TUN_IPSEC_IFACES=()   # TUN interfaces (e.g., tun0) often used by VPN/IPsec wrappers
XFRM_IPSEC_IFACES=()  # Native Linux IPsec/route-based interfaces (XFRM / VTI)
WIFI_IFACES=()        # Wireless interfaces (fallback when no tunnel is present)

for iface in "${ALL_IFACES[@]}"; do
  if [[ "$iface" =~ ^tun[0-9]* ]]; then
    TUN_IPSEC_IFACES+=("$iface")
  elif [[ "$iface" =~ ^(ipsec|xfrm|vti|ip_vti) ]]; then
    XFRM_IPSEC_IFACES+=("$iface")
  elif [[ -d "/sys/class/net/$iface/wireless" || "$iface" =~ ^(wl|wlan) ]]; then
    WIFI_IFACES+=("$iface")
  fi
done

# Priority order: tun* (e.g., tun0) -> xfrm/vti/ipsec -> Wi-Fi -> first non-lo
if (( ${#TUN_IPSEC_IFACES[@]} > 0 )); then
  DEFAULT_IFACE="${TUN_IPSEC_IFACES[0]}"
  DEFAULT_KIND="IPsec/TUN"
elif (( ${#XFRM_IPSEC_IFACES[@]} > 0 )); then
  DEFAULT_IFACE="${XFRM_IPSEC_IFACES[0]}"
  DEFAULT_KIND="IPsec/XFRM-VTI"
elif (( ${#WIFI_IFACES[@]} > 0 )); then
  DEFAULT_IFACE="${WIFI_IFACES[0]}"
  DEFAULT_KIND="Wi-Fi"
else
  DEFAULT_IFACE="${ALL_IFACES[0]:-eth0}"
  DEFAULT_KIND="fallback"
fi

# ---------------------------------------------------------------------------
# 2. Interactive interface selection
# ---------------------------------------------------------------------------
echo "Detected interfaces: ${ALL_IFACES[*]:-none}"
echo "Suggested interface: ${DEFAULT_IFACE} (${DEFAULT_KIND})"
read -r -p "Interface to test [${DEFAULT_IFACE}]: " IFACE
IFACE="${IFACE:-$DEFAULT_IFACE}"

if ! ip link show dev "$IFACE" >/dev/null 2>&1; then
  echo "Error: interface '$IFACE' does not exist." >&2
  exit 1
fi

# ---------------------------------------------------------------------------
# 3. Auto-detect default gateway and prompt interactively for target to test
# ---------------------------------------------------------------------------
DETECTED_GW="$(
  ip -4 route show default dev "$IFACE" 2>/dev/null | awk '/default/ {print $3; exit}'
)"
if [[ -z "$DETECTED_GW" ]]; then
  # Fallback to global IPv4 default gateway if interface-scoped route is absent
  DETECTED_GW="$(ip -4 route show default 2>/dev/null | awk '/default/ {print $3; exit}')"
fi
DEFAULT_TARGET="${DETECTED_GW:-1.1.1.1}"

read -r -p "Gateway / target IP to test [${DEFAULT_TARGET}]: " TARGET
TARGET="${TARGET:-$DEFAULT_TARGET}"

# Read the interface's current MTU from `ip link`
current_mtu="$(
  ip -o link show dev "$IFACE" | awk '{for (i=1; i<=NF; i++) if ($i=="mtu") {print $(i+1); exit}}'
)"

# ---------------------------------------------------------------------------
# 4. Check fragmentation & reassembly (DF cleared: -M dont)
#    On Linux iputils ping, -M <pmtud_opt> controls Path MTU Discovery / DF:
#      -M do      -> always set DF (prohibit fragmentation, even local)
#      -M want    -> set DF unless packet exceeds local interface MTU
#      -M dont    -> never set DF (allow fragmentation)
#      -M prober  -> alternate DF / non-DF probes (version-dependent)
# ---------------------------------------------------------------------------
frag_ok=0
if ping -I "$IFACE" -c 2 -W 2 -M dont -s "$FRAG_TEST_PAYLOAD" "$TARGET" >/dev/null 2>&1; then
  frag_ok=1
fi

# ---------------------------------------------------------------------------
# 5. Binary-search largest ICMP payload with DF set (-M do)
#    IPv4 MTU = ICMP payload + 20 (IPv4 header) + 8 (ICMP header) = payload + 28
# ---------------------------------------------------------------------------
low=512
high=$(( current_mtu - 28 ))
(( high > 1472 )) && high=1472
best_payload=0

while (( low <= high )); do
  mid=$(( (low + high) / 2 ))
  if ping -I "$IFACE" -c 1 -W 2 -M do -s "$mid" "$TARGET" >/dev/null 2>&1; then
    best_payload="$mid"
    low=$(( mid + 1 ))
  else
    high=$(( mid - 1 ))
  fi
done

if (( best_payload == 0 )); then
  echo "Warning: no DF ping succeeded to $TARGET on $IFACE (ICMP may be filtered)." >&2
  exit 1
fi

probed_mtu=$(( best_payload + 28 ))
echo "Result -> iface=$IFACE target=$TARGET current_mtu=$current_mtu probed_mtu=$probed_mtu frag_ok=$frag_ok"

# ---------------------------------------------------------------------------
# 6. Apply MTU ONLY if fragmentation is NOT working and probed MTU is smaller
# ---------------------------------------------------------------------------
if (( frag_ok == 0 && probed_mtu < current_mtu )); then
  echo "Fragmentation failed; setting MTU on $IFACE to $probed_mtu."
  sudo ip link set dev "$IFACE" mtu "$probed_mtu"
  # Verification: confirm the kernel accepted the new MTU
  ip -o link show dev "$IFACE" | awk '{for (i=1; i<=NF; i++) if ($i=="mtu") print "Verified MTU:", $(i+1)}'
else
  echo "MTU unchanged (fragmentation OK or no smaller DF MTU detected)."
fi