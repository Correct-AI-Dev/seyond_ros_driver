#!/usr/bin/env bash
# Reduce Robin W output bandwidth while keeping 10 fps by skipping horizontal points.
#
# Usage:
#   reduce_bandwidth.sh set [a b c d] [lidar_ip]   default interval 1 1 1 1 (every other point)
#   reduce_bandwidth.sh revert [lidar_ip]          back to 0 0 0 0 (all points)
#   reduce_bandwidth.sh get [lidar_ip]             read the current facet_point_interval (undocumented by Seyond)
#
# facet_point_interval takes one value per facet (4 facets). 0 = all points,
# 1 = every other point (about half the bandwidth, double the angular spacing).
# It is applied in software; the laser rate is unchanged. A reboot is needed.
#
# Alternative (not scripted): narrow the horizontal FOV with fov_half_p_angle in the
# calibration YAML. Eight values, a left/right angle pair for each of the 4 facets.
#   Default: [-26.0, 24.0, -34.0, 34.0, -36.0, 37.0, -42.0, 42.0]
# Smaller absolute values narrow the FOV; bandwidth drops in proportion and point
# density inside the FOV is unchanged. The vertical FOV cannot be reduced.
#   innovusion_lidar_util <ip> download_cal_file 0 robinW.yaml       # keep as backup
#   # edit fov_half_p_angle in a copy, then:
#   innovusion_lidar_util <ip> upload_cal_file 0 robinW_fovcut.yaml
#   echo reboot 1 | nc -nv <ip> 8002 -w1
set -euo pipefail

CMD_PORT=8002
usage() { sed -n '4,7p' "$0" | sed 's/^# //' >&2; exit 1; }
send() { echo "$1" | nc -nv "$IP" "$CMD_PORT" -w1; }

ACTION="${1:-}"; shift || true
case "$ACTION" in
  set)
    if [[ $# -ge 4 ]]; then VALS=("$1" "$2" "$3" "$4"); shift 4; else VALS=(1 1 1 1); fi
    for v in "${VALS[@]}"; do [[ "$v" =~ ^[0-9]+$ ]] || usage; done
    IP="${1:-172.168.1.10}"
    send "set_i_config laser facet_point_interval ${VALS[*]}"
    send "reboot 1"
    echo "facet_point_interval set to ${VALS[*]}; LiDAR rebooting."
    ;;
  revert)
    IP="${1:-172.168.1.10}"
    send "set_i_config laser facet_point_interval 0 0 0 0"
    send "reboot 1"
    echo "facet_point_interval reverted to 0 0 0 0; LiDAR rebooting."
    ;;
  get)
    IP="${1:-172.168.1.10}"
    send "get_i_config laser facet_point_interval"
    ;;
  *) usage ;;
esac
