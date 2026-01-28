#!/bin/bash
#
# deploy-tailscale-exit-node.sh
# 
# Automated setup script for a minimal Debian 13 (Trixie) Tailscale exit node.
# Optimized for low power, headless operation on devices like Lenovo ThinkCentre M93p.
#
# Usage:
#   1. Fresh install Debian 13 netinst (SSH server + standard utilities only)
#   2. SSH into the machine
#   3. Run: curl -fsSL https://your-url.com/deploy-tailscale-exit-node.sh | sudo bash
#      Or: sudo bash deploy-tailscale-exit-node.sh
#   4. Reboot
#   5. Run: sudo tailscale up --advertise-exit-node
#   6. Approve exit node in Tailscale admin console
#
# Repository: https://github.com/yourusername/yourrepo
# License: MIT
#

set -e

# ------------------------------------------------------------------------------
# Colors for output
# ------------------------------------------------------------------------------
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# ------------------------------------------------------------------------------
# Helper functions
# ------------------------------------------------------------------------------
info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

error() {
    echo -e "${RED}[ERROR]${NC} $1"
    exit 1
}

# ------------------------------------------------------------------------------
# Pre-flight checks
# ------------------------------------------------------------------------------
if [[ $EUID -ne 0 ]]; then
    error "This script must be run as root (use sudo)"
fi

info "Starting Tailscale exit node deployment..."

# ------------------------------------------------------------------------------
# Install packages
# ------------------------------------------------------------------------------
info "Updating package lists..."
apt update

info "Installing required packages..."
apt install -y \
    curl \
    sudo \
    ufw \
    fail2ban \
    unattended-upgrades \
    watchdog \
    btop \
    powertop \
    tlp \
    ethtool \
    thermald

# ------------------------------------------------------------------------------
# Install Tailscale
# ------------------------------------------------------------------------------
info "Installing Tailscale..."
curl -fsSL https://tailscale.com/install.sh | sh

# ------------------------------------------------------------------------------
# Configure IP forwarding and kernel parameters
# ------------------------------------------------------------------------------
info "Configuring kernel parameters..."

# Remove existing entries if present (avoid duplicates)
sed -i '/net.ipv4.ip_forward/d' /etc/sysctl.conf
sed -i '/net.ipv6.conf.all.forwarding/d' /etc/sysctl.conf
sed -i '/kernel.printk/d' /etc/sysctl.conf

cat >> /etc/sysctl.conf <<EOF

# Tailscale exit node - IP forwarding
net.ipv4.ip_forward = 1
net.ipv6.conf.all.forwarding = 1

# Reduce kernel logging verbosity
kernel.printk = 3 3 3 3
EOF

sysctl -p

# ------------------------------------------------------------------------------
# Configure firewall
# ------------------------------------------------------------------------------
info "Configuring firewall..."
ufw allow ssh
ufw allow 41641/udp comment 'Tailscale'
ufw --force enable

# ------------------------------------------------------------------------------
# Disable unnecessary services
# ------------------------------------------------------------------------------
info "Disabling unnecessary services..."

SERVICES_TO_DISABLE=(
    "ModemManager"
    "keyboard-setup.service"
    "console-setup.service"
    "NetworkManager-wait-online.service"
    "man-db.timer"
    "e2scrub_reap.service"
    "e2scrub_all.timer"
    "wpa_supplicant.service"
    "systemd-pstore.service"
    "wtmpdb-update-boot.service"
    "dpkg-db-backup.timer"
)

for service in "${SERVICES_TO_DISABLE[@]}"; do
    if systemctl list-unit-files | grep -q "^$service"; then
        systemctl disable --now "$service" 2>/dev/null || warn "Could not disable $service (may not exist)"
    fi
done

# ------------------------------------------------------------------------------
# Enable and configure services
# ------------------------------------------------------------------------------
info "Enabling services..."
systemctl enable tlp
systemctl enable watchdog
systemctl enable thermald
systemctl enable fail2ban

# Start TLP now
systemctl start tlp

# ------------------------------------------------------------------------------
# Create powertop auto-tune service
# ------------------------------------------------------------------------------
info "Creating powertop auto-tune service..."

cat > /etc/systemd/system/powertop.service <<EOF
[Unit]
Description=PowerTOP auto-tune
After=multi-user.target

[Service]
Type=oneshot
ExecStart=/usr/sbin/powertop --auto-tune
RemainAfterExit=true

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable powertop

# ------------------------------------------------------------------------------
# Configure GRUB for performance/power optimization
# ------------------------------------------------------------------------------
info "Configuring GRUB..."

# Backup original
cp /etc/default/grub /etc/default/grub.backup

# Update GRUB_CMDLINE_LINUX_DEFAULT
sed -i 's/GRUB_CMDLINE_LINUX_DEFAULT="quiet"/GRUB_CMDLINE_LINUX_DEFAULT="quiet mitigations=off nohz=on"/' /etc/default/grub

# If the line wasn't "quiet" exactly, try a more general approach
if ! grep -q "mitigations=off" /etc/default/grub; then
    sed -i 's/GRUB_CMDLINE_LINUX_DEFAULT="\([^"]*\)"/GRUB_CMDLINE_LINUX_DEFAULT="\1 mitigations=off nohz=on"/' /etc/default/grub
fi

update-grub

# ------------------------------------------------------------------------------
# Configure journal size limits
# ------------------------------------------------------------------------------
info "Configuring journal size limits..."
journalctl --vacuum-size=50M

# Remove existing SystemMaxUse if present
sed -i '/SystemMaxUse/d' /etc/systemd/journald.conf

echo "SystemMaxUse=50M" >> /etc/systemd/journald.conf
systemctl restart systemd-journald

# ------------------------------------------------------------------------------
# Configure unattended upgrades
# ------------------------------------------------------------------------------
info "Configuring automatic security updates..."
echo 'unattended-upgrades unattended-upgrades/enable_auto_updates boolean true' | debconf-set-selections
dpkg-reconfigure -f noninteractive unattended-upgrades

# ------------------------------------------------------------------------------
# Disable Bluetooth
# ------------------------------------------------------------------------------
info "Disabling Bluetooth..."
rfkill block bluetooth 2>/dev/null || warn "rfkill not available or no Bluetooth adapter"

# Mask bluetooth service if it exists
if systemctl list-unit-files | grep -q "^bluetooth.service"; then
    systemctl disable --now bluetooth 2>/dev/null || true
    systemctl mask bluetooth 2>/dev/null || true
fi

# ------------------------------------------------------------------------------
# Add stats alias for all users
# ------------------------------------------------------------------------------
info "Adding 'stats' command alias..."

STATS_ALIAS='alias stats='"'"'echo "CPU: $(top -bn1 | grep Cpu | awk "{print 100-\$8}")% | RAM: $(free -h | awk "/Mem/{print \$3\"/\"\$2}") | Disk: $(df -h / | awk "NR==2{print \$3\"/\"\$2}") | Up: $(uptime -p)"'"'"

# Add to /etc/bash.bashrc so all users get it
echo "" >> /etc/bash.bashrc
echo "# Quick system stats" >> /etc/bash.bashrc
echo "$STATS_ALIAS" >> /etc/bash.bashrc

# ------------------------------------------------------------------------------
# Summary
# ------------------------------------------------------------------------------
echo ""
echo "=============================================================================="
echo -e "${GREEN}Deployment complete!${NC}"
echo "=============================================================================="
echo ""
echo "Next steps:"
echo "  1. Reboot:  sudo reboot"
echo "  2. After reboot, start Tailscale:"
echo "     sudo tailscale up --advertise-exit-node"
echo "  3. Open the URL provided and authenticate"
echo "  4. Go to https://login.tailscale.com/admin/machines"
echo "  5. Find this machine → three dots → Edit route settings"
echo "  6. Enable 'Use as exit node'"
echo ""
echo "Quick commands after setup:"
echo "  stats              - Show CPU/RAM/Disk/Uptime"
echo "  btop               - Live dashboard"
echo "  tailscale status   - Tailscale connection status"
echo "  sudo powertop      - Power consumption details"
echo ""
echo "=============================================================================="
