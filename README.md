
# Linux IPSec VPN (FRITZ!Box / vpnc) MTU and Fragmetation (DF) Fix

- Tailored to FritzBox: A lightweight NetworkManager dispatcher script that automatically lowers the MTU of `tun0` to `1280` whenever an IPSec/vpnc VPN connection comes up. 
- Generic: Adaptive detaction of the maximal possible MTU and setting it up tothe maximul 

## Why?
When connecting from Linux to a FRITZ!Box IPSec VPN (`vpnc`) over a mobile hotspot or restrictive Wi-Fi, small sites (like IP checkers) load fine, while larger sites (like Netflix) hang on the **TLS handshake** or load infinitely. 

IPSec encapsulation adds extra overhead to packets. Combined with the smaller MTU limits of cellular networks, large packets get silently dropped in transit. Setting the tunnel interface MTU to `1280` resolves the issue.

## Installation

1. Clone this repository:
```bash
git clone [https://github.com/YOUR_USERNAME/fritzbox-vpn-mtu-fix.git](https://github.com/YOUR_USERNAME/fritzbox-vpn-mtu-fix.git)
cd fritzbox-vpn-mtu-fix
```

### FRitBox specific

2. Run the installer:

```bash
chmod +x install.sh
sudo ./install.sh 
```

3. Verification :
Reconnect your VPN and run:

```bash
ip link show tun0

```

4. Additional Troubleshooting (Firefox)
If streaming sites still hang over the VPN tunnel after lowering the MTU:
Disable HTTP/3 (QUIC) in Firefox: go to about:config, search for network.http.http3.enable, and set it to false.
Hard-reload the page with Ctrl + Shift + R.
5. Uninstall:

```bash
sudo rm /etc/NetworkManager/dispatcher.d/99-vpn-mtu

```

### Generic also covering FitzBox 

Run the adaptive MTU probe and apply the detected MTU (clamped to `1280`–`1500`):

```bash
chmod +x detect-set-mtu.sh
./detect-mtu.sh <vpn-gateway-or-probe-ip> [iface]

```

Verify with:

```bash
ip link show tun0

```
