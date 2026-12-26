# Linux IPSec VPN (FRITZ!Box / vpnc) MTU Fix

A lightweight NetworkManager dispatcher script that automatically lowers the MTU of `tun0` to `1280` whenever an IPSec/vpnc VPN connection comes up.

## Why?
When connecting from Linux to a FRITZ!Box IPSec VPN (`vpnc`) over a mobile hotspot or restrictive Wi-Fi, small sites (like IP checkers) load fine, while larger sites (like Netflix) hang on the **TLS handshake** or load infinitely. 

IPSec encapsulation adds extra overhead to packets. Combined with the smaller MTU limits of cellular networks, large packets get silently dropped in transit. Setting the tunnel interface MTU to `1280` resolves the issue.

## Installation

1. Clone this repository:
   ```bash
   git clone [https://github.com/YOUR_USERNAME/fritzbox-vpn-mtu-fix.git](https://github.com/YOUR_USERNAME/fritzbox-vpn-mtu-fix.git)
   cd fritzbox-vpn-mtu-fix
