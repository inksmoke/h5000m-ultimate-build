#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# Stage 2: Apply H5000M DTS Fancontrol Patch, Bake ROM files/, Merge .config &
#          Run Strict Post-Defconfig Assertion Gate
# ==============================================================================
# Usage: ./scripts/02_apply_patches_and_config.sh <WRT_DIR> <REPO_DIR>

WRT_DIR="${1:?Usage: $0 <WRT_DIR> <REPO_DIR>}"
REPO_DIR="${2:?Usage: $0 <WRT_DIR> <REPO_DIR>}"

WRT_IP="${WRT_IP:-192.168.10.1}"
WRT_NAME="${WRT_NAME:-OWRT}"
WRT_SSID="${WRT_SSID:-OWRT}"
WRT_WORD="${WRT_WORD:-12345678}"
BUILD_TAG="${BUILD_TAG:-H5000M-Ultimate-$(date +%Y%m%d)}"

# Input validation
printf '%s' "$WRT_IP" | grep -qE '^([0-9]{1,3}\.){3}[0-9]{1,3}$' || {
  echo "::error::Invalid WRT_IP: $WRT_IP"
  exit 1
}
printf '%s' "$WRT_NAME" | grep -qE '^[A-Za-z0-9][A-Za-z0-9_-]*$' || {
  echo "::error::Invalid WRT_NAME: $WRT_NAME"
  exit 1
}
case "$WRT_SSID" in *\'* | *\\*) echo "::error::WRT_SSID contains unsupported quote/backslash"; exit 1 ;; esac
case "$WRT_WORD" in *\'* | *\\*) echo "::error::WRT_WORD contains unsupported quote/backslash"; exit 1 ;; esac
if [ "${#WRT_WORD}" -lt 8 ] || [ "${#WRT_WORD}" -gt 63 ]; then
  echo "::error::WRT_WORD must be 8-63 characters"
  exit 1
fi

# ------------------------------------------------------------------------------
# 1. Apply H5000M DTS Userspace Fancontrol Patch (Eliminates Kernel 50% Floor)
# ------------------------------------------------------------------------------
DTS_FILE="$WRT_DIR/target/linux/mediatek/dts/mt7987a-hiveton-h5000m.dts"
if [ ! -f "$DTS_FILE" ]; then
  echo "::error::H5000M DTS file not found: $DTS_FILE"
  exit 1
fi

if grep -q '/delete-node/ cpu-active-high;' "$DTS_FILE"; then
  echo "==> H5000M DTS fancontrol patch already applied"
else
  echo "==> Applying H5000M DTS userspace fancontrol patch"
  if ! (cd "$WRT_DIR" && patch -p1 --fuzz=3 --batch < "$REPO_DIR/patches/h5000m-userspace-fan-control.patch"); then
    echo "WARN: Context patch did not match cleanly; appending DTS cooling-maps override directly"
    cat >> "$DTS_FILE" <<'DTS_EOF'

/*
 * Fan policy is managed by luci-app-h5000m-fancontrol (Rust v3.x).
 * Keep CPU frequency throttling, hot and critical shutdown trips intact,
 * while preventing the kernel thermal governor from locking PWM at 50%.
 */
&{/thermal-zones/cpu-thermal/cooling-maps} {
	/delete-node/ cpu-active-high;
	/delete-node/ cpu-active-low;
	/delete-node/ cpu-passive;
};
DTS_EOF
  fi
fi

# Hard assertion that the DTS override is in place
for node in cpu-active-high cpu-active-low cpu-passive; do
  grep -q "/delete-node/ ${node};" "$DTS_FILE" || {
    echo "::error::DTS verification failed: missing /delete-node/ ${node}; in $DTS_FILE"
    exit 1
  }
done
echo "==> Verified H5000M DTS fancontrol override in $DTS_FILE"

# ------------------------------------------------------------------------------
# 2. Customize Default LAN IP, Hostname & LuCI Build Stamp
# ------------------------------------------------------------------------------
CFG_GEN="$WRT_DIR/package/base-files/files/bin/config_generate"
if [ -f "$CFG_GEN" ]; then
  sed -i "s/192\.168\.[0-9]*\.[0-9]*/$WRT_IP/g" "$CFG_GEN"
  sed -i "s/hostname='[^']*'/hostname='$WRT_NAME'/g" "$CFG_GEN"
  echo "==> Patched config_generate: IP=$WRT_IP, Hostname=$WRT_NAME"
fi

FLASH_JS="$(find "$WRT_DIR/feeds/luci/modules/luci-mod-system" -type f -name 'flash.js' -print -quit 2>/dev/null || true)"
if [ -n "$FLASH_JS" ]; then
  sed -i "s/192\.168\.[0-9]*\.[0-9]*/$WRT_IP/g" "$FLASH_JS"
fi

SYS_JS="$(find "$WRT_DIR/feeds/luci/modules/luci-mod-status" -type f -name '10_system.js' -print -quit 2>/dev/null || true)"
if [ -n "$SYS_JS" ]; then
  sed -i "s/(\(luciversion || ''\))/(\1) + (' \/ $BUILD_TAG')/g" "$SYS_JS" || true
fi

# ------------------------------------------------------------------------------
# 3. Copy Repo ROM files/ Overlay into wrt/files/
# ------------------------------------------------------------------------------
echo "==> Baking ROM files/ overlay into $WRT_DIR/files/"
mkdir -p "$WRT_DIR/files"
cp -a "$REPO_DIR/files/." "$WRT_DIR/files/"

# Inject build-time LAN IP / hostname / Wi-Fi seed placeholders into uci-defaults
UCI_DEF="$WRT_DIR/files/etc/uci-defaults/99-h5000m-graduation"
if [ -f "$UCI_DEF" ]; then
  sed -i \
    -e "s|__WRT_IP__|$WRT_IP|g" \
    -e "s|__WRT_NAME__|$WRT_NAME|g" \
    -e "s|__WRT_SSID__|$WRT_SSID|g" \
    -e "s|__WRT_WORD__|$WRT_WORD|g" \
    "$UCI_DEF"
fi

# Ensure strict executable permissions & LF line endings on all ROM scripts
find "$WRT_DIR/files" -type f -exec sed -i 's/\r$//' {} + 2>/dev/null || true
chmod 0755 \
  "$WRT_DIR/files/etc/init.d/h5000m-irq-affinity" \
  "$WRT_DIR/files/etc/hotplug.d/net/96-h5000m-eth2-tuning" \
  "$WRT_DIR/files/etc/uci-defaults/99-h5000m-graduation" \
  "$WRT_DIR/files/etc/init.d/adblock-lean" \
  "$WRT_DIR/files/etc/init.d/cake-autorate" \
  "$WRT_DIR/files/usr/libexec/cake-autorate/cake-autorate.sh" \
  "$WRT_DIR/files/usr/libexec/cake-autorate/launcher.sh"
chmod 0644 \
  "$WRT_DIR/files/etc/dnsmasq.resolv.conf" \
  "$WRT_DIR/files/etc/sysctl.d/99-h5000m-tuning.conf" \
  "$WRT_DIR/files/etc/cake-autorate/config.primary.sh" \
  "$WRT_DIR/files/etc/config/qosmate" \
  "$WRT_DIR/files/etc/sysupgrade.conf"

# ------------------------------------------------------------------------------
# 4. Merge .config, Run make defconfig & Assert All Critical Symbols
# ------------------------------------------------------------------------------
echo "==> Writing .config and running make defconfig"
cp -f "$REPO_DIR/configs/h5000m_ultimate.config" "$WRT_DIR/.config"
(cd "$WRT_DIR" && make defconfig)

echo "==> Running strict post-defconfig verification gate"
FAIL=0

assert_yes() {
  local sym="$1"
  if ! grep -qx "${sym}=y" "$WRT_DIR/.config"; then
    echo "::error::[ASSERT FAILED] Expected ${sym}=y after defconfig, found: $(grep -E "^(# )?${sym}[= ]" "$WRT_DIR/.config" || echo '<MISSING>')"
    FAIL=1
  else
    echo "  [OK=y] ${sym}"
  fi
}

assert_not_yes() {
  local sym="$1"
  if grep -qx "${sym}=y" "$WRT_DIR/.config"; then
    echo "::error::[ASSERT FAILED] Expected ${sym} NOT enabled after defconfig, but found =y!"
    FAIL=1
  else
    echo "  [OK!=y] ${sym}"
  fi
}

# Target & Kernel BTF/eBPF
assert_yes CONFIG_TARGET_mediatek_filogic_DEVICE_hiveton_h5000m
assert_yes CONFIG_AUTOREMOVE
assert_yes CONFIG_BPF_TOOLCHAIN_HOST
assert_yes CONFIG_USE_LLVM_HOST
assert_yes CONFIG_KERNEL_DEBUG_INFO_BTF
assert_yes CONFIG_KERNEL_BPF_EVENTS
assert_yes CONFIG_KERNEL_XDP_SOCKETS

# Queueing & TCP
assert_yes CONFIG_PACKAGE_kmod-sched-cake
assert_yes CONFIG_PACKAGE_kmod-sched-dualpi2
assert_yes CONFIG_PACKAGE_kmod-tcp-bbr
assert_yes CONFIG_PACKAGE_kmod-sched-ctinfo
assert_yes CONFIG_PACKAGE_kmod-ifb

# Graduation Stack
assert_yes CONFIG_PACKAGE_daed
assert_yes CONFIG_PACKAGE_daed-geoip
assert_yes CONFIG_PACKAGE_daed-geosite
assert_yes CONFIG_PACKAGE_luci-app-daed
assert_yes CONFIG_PACKAGE_luci-i18n-daed-zh-cn
assert_yes CONFIG_PACKAGE_dnsmasq-full
assert_yes CONFIG_PACKAGE_qosmate
assert_yes CONFIG_PACKAGE_luci-app-qosmate
assert_yes CONFIG_PACKAGE_luci-i18n-qosmate-zh-cn
assert_yes CONFIG_PACKAGE_bandix
assert_yes CONFIG_PACKAGE_luci-app-bandix
assert_yes CONFIG_PACKAGE_luci-i18n-bandix-zh-cn
assert_yes CONFIG_PACKAGE_luci-app-mt5700
assert_yes CONFIG_PACKAGE_luci-i18n-mt5700-zh-cn
assert_yes CONFIG_PACKAGE_luci-app-h5000m-fancontrol
assert_yes CONFIG_PACKAGE_luci-i18n-h5000m-fancontrol-zh-cn
assert_yes CONFIG_PACKAGE_luci-app-h5000m-netmode
assert_yes CONFIG_PACKAGE_luci-i18n-h5000m-netmode-zh-cn
assert_yes CONFIG_PACKAGE_lucky
assert_yes CONFIG_PACKAGE_luci-app-lucky
assert_yes CONFIG_PACKAGE_luci-i18n-lucky-zh-cn
assert_yes CONFIG_PACKAGE_etherwake
assert_yes CONFIG_PACKAGE_samba4-admin
assert_yes CONFIG_PACKAGE_luci-theme-vantage
assert_yes CONFIG_PACKAGE_luci-app-vantage
assert_yes CONFIG_PACKAGE_luci-theme-aurora
assert_yes CONFIG_PACKAGE_luci-app-aurora-config
assert_yes CONFIG_PACKAGE_luci-i18n-aurora-config-zh-cn
assert_yes CONFIG_PACKAGE_luci-theme-argon
assert_yes CONFIG_PACKAGE_luci-app-argon-config
assert_yes CONFIG_PACKAGE_luci-i18n-argon-config-zh-cn
assert_yes CONFIG_PACKAGE_fping
assert_yes CONFIG_PACKAGE_iputils-ping
assert_yes CONFIG_PACKAGE_bash
assert_yes CONFIG_PACKAGE_gawk
assert_yes CONFIG_PACKAGE_jq

# User-Kept Services
assert_yes CONFIG_PACKAGE_luci-app-samba4
assert_yes CONFIG_PACKAGE_wsdd2
assert_yes CONFIG_PACKAGE_usbmuxd
assert_yes CONFIG_PACKAGE_avahi-dbus-daemon
assert_yes CONFIG_PACKAGE_luci-app-ttyd

# Mutually Exclusive / Pruned Packages MUST be off
assert_not_yes CONFIG_PACKAGE_dnsmasq
assert_not_yes CONFIG_PACKAGE_luci-app-mt5700m
assert_not_yes CONFIG_PACKAGE_luci-app-homeproxy
assert_not_yes CONFIG_PACKAGE_luci-app-easytier
assert_not_yes CONFIG_PACKAGE_luci-app-gecoosac
assert_not_yes CONFIG_PACKAGE_luci-app-wolultra
assert_not_yes CONFIG_PACKAGE_luci-app-upnp
assert_not_yes CONFIG_PACKAGE_kmod-ovpn-backports

if [ "$FAIL" -ne 0 ]; then
  echo "::error::Post-defconfig assertion gate FAILED! Aborting before long compile."
  exit 1
fi

echo "==> Stage 2 (02_apply_patches_and_config.sh) PASSED all assertions!"
