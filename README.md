# Debian Tailscale Exit Node Deploy Script
# Created by Claude Code because I'm lazy and it types faster than I do :P

Automated setup script for a minimal Debian 13 (Trixie) Tailscale exit node, optimized for low power, headless 24/7 operation.

## Target Hardware

Originally built for **Lenovo ThinkCentre**, but works on any x86_64 machine:

- Low power (~5-10W idle after optimization)
- Silent/quiet operation
- Small footprint
- Reliable for 24/7 use

## What This Script Does

- ✅ Installs Tailscale and configures as exit node
- ✅ Enables IP forwarding
- ✅ Configures UFW firewall (SSH + Tailscale only)
- ✅ Installs fail2ban for brute force protection
- ✅ Enables automatic security updates
- ✅ Installs watchdog for auto-reboot on freeze
- ✅ Disables unnecessary services (ModemManager, Bluetooth, etc.)
- ✅ Configures power management (TLP, powertop auto-tune)
- ✅ Applies kernel optimizations (tickless mode, disabled mitigations)
- ✅ Limits journal size to prevent disk bloat
- ✅ Adds `stats` command for quick system overview

## Prerequisites

1. Fresh Debian 13 (Trixie) installation
2. During install, select **only**:
   - ☑️ SSH server
   - ☑️ Standard system utilities
3. Network connectivity

## Usage

### Direct Download and Run

```bash
curl -fsSL https://raw.githubusercontent.com/YOURUSERNAME/YOURREPO/main/deploy-tailscale-exit-node.sh | sudo bash
```

### After Script Completes

```bash
# Reboot to apply GRUB changes
sudo reboot

# After reboot, start Tailscale
sudo tailscale up --advertise-exit-node
```

Then:
1. Open the authentication URL provided
2. Go to [Tailscale Admin Console](https://login.tailscale.com/admin/machines)
3. Find your machine → **⋮** → **Edit route settings**
4. Enable **"Use as exit node"**

## Quick Commands

| Command | Description |
|---------|-------------|
| `stats` | Quick CPU/RAM/Disk/Uptime overview |
| `btop` | Live system dashboard |
| `tailscale status` | Tailscale connection status |
| `sudo powertop` | Power consumption details |
| `sudo tlp-stat -s` | TLP power management status |

## Expected Idle Performance

```
CPU:   ~2-5%
RAM:   ~450-500 MB
Disk:  ~1.5 GB used
Power: ~5-10W
```

## Security Notes

⚠️ This script disables Spectre/Meltdown mitigations (`mitigations=off`) for better performance. This is acceptable for a dedicated single-purpose machine running only trusted code (Tailscale + SSH), but understand the tradeoff.

If you need mitigations enabled, edit `/etc/default/grub` after running the script and remove `mitigations=off`, then run `sudo update-grub` and reboot.

## Services Disabled

These services are disabled to reduce overhead:

- `ModemManager` - No cellular modems
- `keyboard-setup.service` - Headless, no local keyboard config needed
- `console-setup.service` - Headless, no local console config needed
- `NetworkManager-wait-online.service` - Speeds up boot
- `wpa_supplicant.service` - Not needed if using Ethernet
- `man-db.timer` - Man page indexing
- `e2scrub_reap.service` / `e2scrub_all.timer` - Filesystem scrubbing
- `systemd-pstore.service` - Kernel crash dumps
- `wtmpdb-update-boot.service` - Login records
- `dpkg-db-backup.timer` - Package database backups
- `bluetooth.service` - Bluetooth

## BIOS Recommendations

- Enable **"Power On after Power Loss"** for auto-restart after outages
- Disable unused ports (serial, parallel, audio if not needed)
- Disable Virtualization (VT-x/VT-d) if not running VMs

## License

MIT
