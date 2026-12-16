# Correct-AI branch: Seyond Robin W (W1G) on ROS 2 Humble

This is the `correctai` branch of Correct-AI-Dev's fork of
[Seyond-Inc/seyond_ros_driver](https://github.com/Seyond-Inc/seyond_ros_driver). It is the
driver we run for the Seyond Robin W1G LiDAR, plus our configuration and the setup scripts each
unit needs before it works on our 10/100 Mbit/s vehicle network.

| | |
|---|---|
| Driver | upstream v1.0.5, unmodified |
| SDK | submodule `src/seyond_lidar_ros/src/seyond_sdk` → [Correct-AI-Dev/inno-lidar-sdk](https://github.com/Correct-AI-Dev/inno-lidar-sdk) at tag `release-3.103.13` (upstream v1.0.5 pins 3.103.10) |
| ROS | ROS 2 Humble, Ubuntu 22.04 |
| Hosts tested | x86 laptop, NVIDIA Jetson Orin NX |
| Our additions | this `correctai/` folder and the submodule URL in `.gitmodules` |

`main` on both forks tracks upstream and is never changed here. Seyond's `LICENSE` and copyright
notices are unchanged; both repositories are under Seyond's BSD licence.

Internal background (correspondence with Seyond, measurements, cabling and pinouts, open
questions): **CORP RPT - Seyond Robin W1G Technical Correspondence and Integration Notes**
([Drive](https://docs.google.com/document/d/19jLePxEWQY9NwIoz3MYbRhzsj_gUuD6AHTN7kidD0Jw/edit),
Correct-AI access only).

## What has been done

- **Evaluation, Oct–Nov 2026:** a loaner Robin W1G (firmware `rwg-release-2835.2026-02-10`) on a
  MetAdaptor 3.0 (no PoE) at 12 V DC ran with this driver on an x86 laptop and an Orin NX, with
  SDK 3.103.4 and 3.103.13.
- **100 Mbit/s link solved:** the Robin W defaults to 1000 Mbit/s; on a 10/100 switch the link LED
  comes on but nothing passes (no ping, no ARP). Setting the LiDAR's PHY to 100 fixes it
  (`scripts/set_network_speed.sh`).
- **Reconnect after power cycle solved:** saving the UDP destination on the LiDAR makes data resume
  about 23 s after a power cycle with no software restart (`scripts/save_udp_destination.sh`).
- **Time sync:** gPTP with the host as master, LiDAR locked with offsets mostly within ±16 ns;
  a CAN IMU aligned to the LiDAR to +1 ms ±3 ms (see [Time sync](#time-sync)).
- **This branch:** SDK pinned to 3.103.13, our config and scripts added, built with
  `build.bash` on Humble (x86). The scripts follow the commands Seyond gave us but have not yet
  been run from this repository against a unit.

## Measured performance (loaner, single return, 10 fps)

| | |
|---|---|
| Data rate | about 54 Mbit/s at 100M (Seyond quotes about 60); 41–57 Mbit/s at 1000M |
| Point rate | about 1.2 million points/s |
| Frame rate | steady 10 Hz with PTP (spec 10–20 fps) |
| Vertical FOV | about −56° to +13° measured (spec 70°, −55° to +15°) |
| Reconnect after power cycle | about 23 s, with the UDP destination saved |

## Build

```bash
git clone --recurse-submodules -b correctai https://github.com/Correct-AI-Dev/seyond_ros_driver.git
cd seyond_ros_driver
source /opt/ros/humble/setup.bash
./build.bash            # builds the SDK client library, then the driver with colcon
source install/setup.bash
```

`build.bash` reuses `src/seyond_lidar_ros/src/seyond_sdk/lib/libinnolidarsdkclient.a` if it
exists. When moving between x86 and the Orin (aarch64), delete the SDK's `lib/` output first so
it is rebuilt for that platform. A warning that pcap features are disabled is expected.

## Run

```bash
ros2 launch seyond start.py config_path:=$PWD/correctai/config/robin_w_cai.yaml
```

`correctai/config/robin_w_cai.yaml` is a copy of `src/seyond_lidar_ros/config/config.yaml` with
our settings (currently the same as Seyond's defaults):

| Setting | Value |
|---|---|
| lidar_ip | 172.168.1.10 |
| udp_port | 8010 (command port is 8002) |
| multiple_return | 1 (single return; required at 100 Mbit/s) |
| frame_id | seyond |
| topic_prefix | /seyond_lidar → `/seyond_lidar/pointcloud`, `/packet`, `/imu` |

The host needs an address on the LiDAR's subnet, for example `172.168.1.100/24`.

**Topic names changed.** The Nov 2026 bench work used an older driver that published
`/iv_points` and `/iv_packets` (also used by the time-sync scripts). v1.0.5 publishes
`<topic_prefix>/pointcloud`. Update subscribers and recording scripts.

## Setting up a new unit

Every Robin W leaves Seyond at 1000 Mbit/s with no saved UDP destination. Before using one on
our 10/100 hardware, connect it to a host at gigabit (or directly) and:

1. **Set 100 Mbit/s:** `correctai/scripts/set_network_speed.sh 100`, then power-cycle.
2. **Save the UDP destination:** `correctai/scripts/save_udp_destination.sh <host_ip> 8010`,
   then power-cycle.
3. Confirm the point cloud resumes on its own after another power cycle (about 23 s).
4. Before returning a unit to Seyond, set it back to 1000 (`set_network_speed.sh 1000`) or label it.

## Scripts

All default to LiDAR IP 172.168.1.10 and send commands to port 8002 with `nc`.

### `scripts/set_network_speed.sh <100|1000> [ip]`

Sends `set_i_config network speed N`, reads it back with `get_i_config network speed`, and
reminds you to power-cycle. The new speed applies only after a power cycle.

### `scripts/save_udp_destination.sh <host_ip> [udp_port] [lidar_ip]`

Without a saved UDP destination the driver sets one temporarily at start-up, and a LiDAR power
cycle clears it, so the driver stops receiving data. This script downloads `PCS_ENV` with
`innovusion_lidar_util`, keeps a timestamped backup (`PCS_ENV_<ip>_<time>.orig`), sets `UDP_IP`
and the UDP data port, shows the diff, asks before uploading, and reminds you to power-cycle.

- `LIDAR_UTIL=/path/to/innovusion_lidar_util` if it is not at
  `src/seyond_lidar_ros/src/seyond_sdk/apps/tools/lidar_util/`.
- Seyond has not documented the name of the data-port key in `PCS_ENV`. The script looks for
  `UDP_PORT_DATA`, `UDP_DATA_PORT` or `UDP_PORT`; if none is present it prints the UDP lines and
  uploads nothing. Re-run with `PORT_KEY=<name>`. Please record the real key name here once seen.
- `YES=1` skips the confirmation. To undo, upload the `.orig` backup with
  `innovusion_lidar_util <ip> upload_internal_file PCS_ENV <file>`.

### `scripts/reduce_bandwidth.sh set [a b c d] | revert | get [ip]`

Not needed so far: single return at 100M fits. If more headroom is needed while keeping 10 fps:

- **Skip horizontal points** (scripted): `set` sends
  `set_i_config laser facet_point_interval a b c d` (default `1 1 1 1`, every other point on all
  4 facets, roughly half the bandwidth and double the angular spacing) then `reboot 1`; `revert`
  sets `0 0 0 0`. `get` uses an undocumented command and may not work.
- **Narrow the horizontal FOV** (manual, described in the script header): edit `fov_half_p_angle`
  in the calibration file, default `[-26.0, 24.0, -34.0, 34.0, -36.0, 37.0, -42.0, 42.0]` (a
  left/right pair per facet). Bandwidth drops in proportion; density inside the FOV is unchanged.
  The vertical FOV cannot be reduced.

## 100 Mbit/s and single return

- At 100 Mbit/s the Robin W is supported long-term **with single return only**
  (`multiple_return: 1`). Dual return needs 1000 Mbit/s.
- Seyond expected no difference in output format between 100M and 1000M but did not confirm it.
- A 100M link needs only two pairs (RJ45 pins 1-2 and 3-6). This works on the bench; Seyond has
  not confirmed it.

## Time sync

Measured on an Orin NX on 3 Nov 2026 with a MicroStrain MV5-AR IMU on CAN (J1939, 250 kbit/s).

- **LiDAR clock:** the host runs `ptp4l` as gPTP master (linuxptp `automotive-master.cfg`,
  software timestamping `-S`); the LiDAR is a gPTP slave and reports `PTP_LOCKED`. Works through
  the switch. PTPv2 over UDP also works but is not in use.
- **Use per-point timestamps, not the PointCloud2 header stamp.** Each point carries an absolute
  float64 time on the gPTP clock. The header stamp is about 7.5 ms after a frame's *last* point
  and about 100 ms after its first; timing against it gave an error of about 80 ms.
- **CAN IMU:** stamp each frame with the kernel receive time (`SO_TIMESTAMPNS`), stamp each cycle
  with its first frame, and add a measured constant: `stamp_offset_ms = -17` for the MV5 at
  100 Hz / 40 Hz filter. Result: +1 ms ±3 ms against the LiDAR. Re-measure if the IMU rate or
  filter changes.
- **FAST-LIO:** restamp each Robin frame to its earliest point and add per-point `time` and
  `ring` fields, otherwise FAST-LIO silently falls back to spinning-LiDAR timing.
  `time_offset_lidar_to_imu: 0.0`.
- The setup (ptp4l, interface address) is manual and lost on reboot.

The `ptp/` folder for this branch (gPTP master config and time-sync scripts) has not been added
yet. Full method and results: *LiDAR ↔ CAN IMU time sync* (internal Drive doc, linked from the
integration notes above).

## Mounting and field of view

- Vertical FOV 70° (−55° to +15°), fixed by the scan pattern; only about 15° is above horizontal.
  Seyond recommends mounting level or tilted up 0° to +5° for detection at range.
- Range 70 m at 10% reflectivity, 150 m maximum: a near- to mid-field sensor.
- Power: Robin W1G rated 9–28 V; run at 12 V on the bench through a MetAdaptor 3.0.

## Known gaps and open questions with Seyond

- Data-port key name in `PCS_ENV` (see above).
- Whether units can ship already set to 100 Mbit/s with the UDP destination saved.
- Behaviour when the supply dips to about 12 V during engine cranking, and recommended spike
  protection on 24 V vehicles.
- Whether the PoE MetAdaptor 2.0 runs from passive 48 V without a PoE handshake.
- Cold-start time after a −40 °C soak; peak power at start-up and at −40 °C.
- A dimensioned drawing of the LiDAR origin and axes relative to the mounting holes (needed for
  extrinsic calibration; a STEP model is available internally).
- A firmware region-of-interest option for the vertical FOV.

## Not in this repository

MetaView, SDK tarballs, `.inno_pc` recordings, rosbags/MCAP files, calibration files from units,
and any passwords, keys or tokens. They stay on the internal Drive. **This fork is public**
(GitHub keeps forks of public repositories public), so do not add internal or customer
information here either.
