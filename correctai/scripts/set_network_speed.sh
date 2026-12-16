#!/usr/bin/env bash
# Set the Robin W Ethernet PHY speed (100 or 1000 Mbit/s) over the command port.
# Usage: set_network_speed.sh <100|1000> [lidar_ip]   (default ip 172.168.1.10)
# The new speed takes effect only after a power cycle of the LiDAR.
set -euo pipefail

usage() { echo "Usage: $0 <100|1000> [lidar_ip]" >&2; exit 1; }

SPEED="${1:-}"
IP="${2:-172.168.1.10}"
CMD_PORT=8002

[[ "$SPEED" == "100" || "$SPEED" == "1000" ]] || usage
command -v nc >/dev/null || { echo "nc (netcat) is required" >&2; exit 1; }

echo ">> set_i_config network speed $SPEED -> $IP:$CMD_PORT"
echo "set_i_config network speed $SPEED" | nc -nv "$IP" "$CMD_PORT" -w1
echo
echo ">> get_i_config network speed (read back)"
echo "get_i_config network speed" | nc -nv "$IP" "$CMD_PORT" -w1
echo
echo "REMINDER: power-cycle the LiDAR for the new speed to take effect,"
echo "then reconnect it at ${SPEED} Mbit/s. At 100 Mbit/s use single return only"
echo "(multiple_return: 1)."
