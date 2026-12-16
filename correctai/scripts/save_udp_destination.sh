#!/usr/bin/env bash
# Save the UDP destination (host IP and data port) in the LiDAR's PCS_ENV so the
# ROS 2 driver resumes after a LiDAR power cycle without a software restart.
#
# Usage: save_udp_destination.sh <host_ip> [udp_port] [lidar_ip]
#   host_ip   IP of the computer running the driver (or a multicast group)
#   udp_port  must match udp_port in the driver config (default 8010)
#   lidar_ip  default 172.168.1.10
#
# Environment:
#   LIDAR_UTIL  path to innovusion_lidar_util (default: the one in the SDK submodule,
#               src/seyond_lidar_ros/src/seyond_sdk/apps/tools/lidar_util/)
#   PORT_KEY    name of the UDP data-port key in PCS_ENV, if auto-detection fails
#   YES=1       upload without asking for confirmation
set -euo pipefail

usage() { echo "Usage: $0 <host_ip> [udp_port] [lidar_ip]" >&2; exit 1; }

HOST_IP="${1:-}"; [[ -n "$HOST_IP" ]] || usage
UDP_PORT="${2:-8010}"
LIDAR_IP="${3:-172.168.1.10}"
[[ "$UDP_PORT" =~ ^[0-9]+$ ]] || { echo "udp_port must be a number" >&2; exit 1; }

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
LIDAR_UTIL="${LIDAR_UTIL:-$REPO_ROOT/src/seyond_lidar_ros/src/seyond_sdk/apps/tools/lidar_util/innovusion_lidar_util}"
[[ -x "$LIDAR_UTIL" ]] || { echo "innovusion_lidar_util not found or not executable: $LIDAR_UTIL (set LIDAR_UTIL)" >&2; exit 1; }

STAMP="$(date +%Y%m%d_%H%M%S)"
WORK_DIR="${WORK_DIR:-$PWD}"
ORIG="$WORK_DIR/PCS_ENV_${LIDAR_IP}_${STAMP}.orig"
NEW="$WORK_DIR/PCS_ENV_${LIDAR_IP}_${STAMP}.new"

echo ">> Downloading PCS_ENV from $LIDAR_IP"
"$LIDAR_UTIL" "$LIDAR_IP" download_internal_file PCS_ENV "$ORIG"
[[ -s "$ORIG" ]] || { echo "Download failed or file is empty: $ORIG" >&2; exit 1; }
echo "   backup kept at $ORIG"
cp "$ORIG" "$NEW"

# UDP_IP: replace an existing (possibly commented-out) line, else append.
if grep -qE '^[#[:space:]]*UDP_IP=' "$NEW"; then
  sed -i -E "s|^[#[:space:]]*UDP_IP=.*|UDP_IP=${HOST_IP}|" "$NEW"
else
  echo "UDP_IP=${HOST_IP}" >> "$NEW"
fi

# UDP data port: the key name is not documented, so detect it from known names.
if [[ -z "${PORT_KEY:-}" ]]; then
  for k in UDP_PORT_DATA UDP_DATA_PORT UDP_PORT; do
    if grep -qE "^[#[:space:]]*${k}=" "$NEW"; then PORT_KEY="$k"; break; fi
  done
fi
if [[ -z "${PORT_KEY:-}" ]] || ! grep -qE "^[#[:space:]]*${PORT_KEY}=" "$NEW"; then
  echo "Could not find the UDP data-port key in PCS_ENV. UDP-related lines:" >&2
  grep -n -i 'udp' "$NEW" >&2 || true
  echo "Re-run with PORT_KEY=<key name>. Nothing was uploaded." >&2
  exit 1
fi
sed -i -E "s|^[#[:space:]]*${PORT_KEY}=.*|${PORT_KEY}=${UDP_PORT}|" "$NEW"

echo ">> Changes to PCS_ENV:"
diff -u "$ORIG" "$NEW" || true

if [[ "${YES:-0}" != "1" ]]; then
  read -r -p "Upload this PCS_ENV to $LIDAR_IP? [y/N] " ans
  [[ "$ans" =~ ^[Yy]$ ]] || { echo "Not uploaded. Edited copy: $NEW"; exit 0; }
fi

echo ">> Uploading PCS_ENV to $LIDAR_IP"
"$LIDAR_UTIL" "$LIDAR_IP" upload_internal_file PCS_ENV "$NEW"
echo
echo "REMINDER: power-cycle the LiDAR. After about 23 s it should send data to"
echo "${HOST_IP}:${UDP_PORT} on its own. To restore: upload $ORIG the same way."
