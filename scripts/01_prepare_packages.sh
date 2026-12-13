#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# Stage 1: Clone, validate, patch & prepare all custom packages and ROM scripts
# ==============================================================================
# Usage: ./scripts/01_prepare_packages.sh <WRT_DIR> <REPO_DIR>

WRT_DIR="${1:?Usage: $0 <WRT_DIR> <REPO_DIR>}"
REPO_DIR="${2:?Usage: $0 <WRT_DIR> <REPO_DIR>}"
PKG_DIR="$WRT_DIR/package"

if [ ! -d "$PKG_DIR" ]; then
  echo "::error::OpenWrt package directory not found: $PKG_DIR"
  exit 1
fi

clone_repo() {
  local repo="$1"
  local branch="$2"
  local dest="$3"

  echo "==> Cloning https://github.com/${repo}.git (branch: ${branch}) -> ${dest}"
  rm -rf "$dest"
  for attempt in 1 2 3; do
    if git clone --depth=1 --single-branch --branch "$branch" \
      "https://github.com/${repo}.git" "$dest"; then
      return 0
    fi
    echo "WARN: git clone attempt ${attempt} failed for ${repo}, retrying in 5s..."
    rm -rf "$dest"
    sleep 5
  done
  echo "::error::Failed to clone ${repo} after 3 attempts"
  exit 1
}

# ------------------------------------------------------------------------------
# 1. Clone Custom Packages into wrt/package/
# ------------------------------------------------------------------------------
clone_repo "LianXia233/luci-app-mt5700" "main" "$PKG_DIR/luci-app-mt5700"
clone_repo "LianXia233/luci-app-h5000m-fancontrol" "main" "$PKG_DIR/luci-app-h5000m-fancontrol"
clone_repo "FAN789/luci-app-h5000m-netmode" "main" "$PKG_DIR/luci-app-h5000m-netmode"
clone_repo "hudra0/qosmate" "main" "$PKG_DIR/qosmate"
clone_repo "hudra0/luci-app-qosmate" "main" "$PKG_DIR/luci-app-qosmate"
clone_repo "timsaya/openwrt-bandix" "main" "$PKG_DIR/openwrt-bandix"
clone_repo "timsaya/luci-app-bandix" "main" "$PKG_DIR/luci-app-bandix"
clone_repo "anothaDev/luci-theme-vantage" "main" "$PKG_DIR/luci-theme-vantage"
clone_repo "eamonxg/luci-theme-aurora" "master" "$PKG_DIR/luci-theme-aurora"
clone_repo "eamonxg/luci-app-aurora-config" "master" "$PKG_DIR/luci-app-aurora-config"
# Replace feed's older luci-theme-argon cleanly with sbwml's openwrt-25.12 bundle (theme + config UI)
rm -rf "$WRT_DIR/feeds/luci/themes/luci-theme-argon" \
       "$WRT_DIR/feeds/luci/applications/luci-app-argon-config" \
       "$PKG_DIR/feeds/luci/luci-theme-argon" \
       "$PKG_DIR/feeds/luci/luci-app-argon-config"
clone_repo "sbwml/luci-theme-argon" "openwrt-25.12" "$PKG_DIR/luci-theme-argon"
clone_repo "gdy666/luci-app-lucky" "main" "$PKG_DIR/luci-app-lucky"

# Normalize CRLF and executable bits across all cloned repos
echo "==> Normalizing line endings and script permissions across custom packages"
for d in luci-app-mt5700 luci-app-h5000m-fancontrol luci-app-h5000m-netmode \
         qosmate luci-app-qosmate openwrt-bandix luci-app-bandix \
         luci-theme-vantage luci-theme-aurora luci-app-aurora-config luci-theme-argon \
         luci-app-lucky; do
  find "$PKG_DIR/$d" -type f \
    \( -name '*.sh' -o -name '*.js' -o -name '*.json' -o -name '*.po' -o -name '*.toml' -o -name 'Makefile' -o -name 'qosmate*' \) \
    -exec sed -i 's/\r$//' {} + 2>/dev/null || true
  find "$PKG_DIR/$d" -type f -name '*.sh' -exec chmod 0755 {} + 2>/dev/null || true
done
for exec_dir in \
  "$PKG_DIR/luci-app-h5000m-fancontrol/root/etc/init.d" \
  "$PKG_DIR/luci-app-h5000m-fancontrol/root/etc/uci-defaults" \
  "$PKG_DIR/luci-app-h5000m-fancontrol/root/usr/sbin" \
  "$PKG_DIR/luci-app-h5000m-netmode/root/etc/hotplug.d/iface" \
  "$PKG_DIR/luci-app-h5000m-netmode/root/etc/uci-defaults" \
  "$PKG_DIR/luci-app-h5000m-netmode/root/usr/sbin" \
  "$PKG_DIR/luci-app-mt5700/root/etc/init.d" \
  "$PKG_DIR/luci-app-mt5700/root/etc/uci-defaults" \
  "$PKG_DIR/luci-app-mt5700/root/etc/hotplug.d/iface" \
  "$PKG_DIR/luci-app-mt5700/root/etc/hotplug.d/usb"; do
  [ -d "$exec_dir" ] && find "$exec_dir" -type f -exec chmod 0755 {} + 2>/dev/null || true
done

# ------------------------------------------------------------------------------
# 2. Validate Rust Package Layouts & Inject Prebuilt Hooks
# ------------------------------------------------------------------------------
echo "==> Validating luci-app-mt5700 and injecting MT5700_PREBUILT_HOOK"
for f in Makefile src/Makefile src/rust/Cargo.toml src/rust/Cargo.lock; do
  [ -f "$PKG_DIR/luci-app-mt5700/$f" ] || {
    echo "::error::LianXia233/luci-app-mt5700 missing expected file: $f"
    exit 1
  }
done

python3 - "$PKG_DIR/luci-app-mt5700/src/Makefile" <<'PY'
import io, re, sys
path = sys.argv[1]
src = io.open(path, encoding='utf-8').read()
if 'MT5700_PREBUILT_HOOK' in src:
    print('luci-app-mt5700: MT5700_PREBUILT_HOOK already present')
    sys.exit(0)
if re.search(r'^install:', src, re.M) is None:
    sys.exit('ERROR: luci-app-mt5700/src/Makefile missing install target')
new_compile = '''# ==== MT5700_PREBUILT_HOOK ====
compile:
\t@if [ -x "$(CURDIR)/prebuilt/mt5700d" ]; then \\
\t\techo "==> [mt5700] using CI prebuilt binary: $(CURDIR)/prebuilt/mt5700d"; \\
\t\tmkdir -p "$(dir $(BIN))"; \\
\t\tcp -f "$(CURDIR)/prebuilt/mt5700d" "$(BIN)"; \\
\telse \\
\t\techo "==> [mt5700] cargo build fallback"; \\
\t\tcd $(RUST_DIR) && \\
\t\t\tCARGO_TARGET_DIR="$(CARGO_TARGET_DIR)" \\
\t\t\tcargo build $(CARGO_BUILD_STD_FLAGS) --release --target $(RUST_TARGET); \\
\tfi
\ttest -x "$(BIN)" || { echo "ERROR: missing mt5700d binary $(BIN)"; exit 1; }

'''
patched, n = re.subn(r'(?ms)^compile:.*?(?=^install:)', new_compile, src)
if n != 1:
    sys.exit(f'ERROR: expected 1 compile target in mt5700 src/Makefile, got {n}')
io.open(path, 'w', encoding='utf-8', newline='\n').write(patched)
print('luci-app-mt5700: MT5700_PREBUILT_HOOK injected cleanly')
PY

echo "==> Validating luci-app-h5000m-fancontrol (Rust v3.x) and injecting H5000M_FANCONTROL_PREBUILT_HOOK"
for f in Makefile src/Makefile src/Cargo.toml src/Cargo.lock src/src/main.rs; do
  [ -f "$PKG_DIR/luci-app-h5000m-fancontrol/$f" ] || {
    echo "::error::LianXia233/luci-app-h5000m-fancontrol missing expected file: $f"
    exit 1
  }
done

python3 - "$PKG_DIR/luci-app-h5000m-fancontrol/src/Makefile" <<'PY'
import io, re, sys
path = sys.argv[1]
src = io.open(path, encoding='utf-8').read()
if 'H5000M_FANCONTROL_PREBUILT_HOOK' in src:
    print('luci-app-h5000m-fancontrol: H5000M_FANCONTROL_PREBUILT_HOOK already present')
    sys.exit(0)
if re.search(r'^install:', src, re.M) is None:
    sys.exit('ERROR: luci-app-h5000m-fancontrol/src/Makefile missing install target')
downgraded, n = re.subn(
    r'^\$\(error (h5000m-fancontrol: cargo not found in PATH)',
    r'$(warning \1',
    src,
    flags=re.M,
)
if n != 1:
    sys.exit(f'ERROR: expected 1 cargo check in fancontrol src/Makefile, got {n}')
new_compile = '''# ==== H5000M_FANCONTROL_PREBUILT_HOOK ====
compile:
\t@if [ -x "$(CURDIR)/prebuilt/h5000m-fancontrol" ]; then \\
\t\techo "==> [h5000m-fancontrol] using CI prebuilt binary: $(CURDIR)/prebuilt/h5000m-fancontrol"; \\
\t\tmkdir -p $(dir $(BINARY)); \\
\t\tcp -f "$(CURDIR)/prebuilt/h5000m-fancontrol" "$(BINARY)"; \\
\telse \\
\t\techo "==> [h5000m-fancontrol] cargo build fallback"; \\
\t\t$(CARGO) build $(CARGO_FLAGS); \\
\tfi
\t@test -x $(BINARY) || { echo 'ERROR: $(BINARY) missing after build' >&2; exit 1; }
\t@if command -v file >/dev/null 2>&1; then \\
\t\tfile $(BINARY) | grep -q '$(FILE_MACHINE_$(RUST_TARGET))' || { \\
\t\t\techo 'ERROR: $(BINARY) is not a $(RUST_TARGET) ELF binary' >&2; \\
\t\t\texit 1; \\
\t\t}; \\
\tfi

'''
patched, n = re.subn(r'(?ms)^compile:.*?(?=^clean:)', new_compile, downgraded)
if n != 1:
    sys.exit(f'ERROR: expected 1 compile target in fancontrol src/Makefile, got {n}')
io.open(path, 'w', encoding='utf-8', newline='\n').write(patched)
print('luci-app-h5000m-fancontrol: H5000M_FANCONTROL_PREBUILT_HOOK injected cleanly')
PY

# ------------------------------------------------------------------------------
# 3. Populate timsaya/openwrt-bandix real version & aarch64 SHA256
# ------------------------------------------------------------------------------
echo "==> Populating timsaya/openwrt-bandix release version & aarch64 SHA256"
BANDIX_MK="$PKG_DIR/openwrt-bandix/openwrt-bandix/Makefile"
if [ ! -f "$BANDIX_MK" ]; then
  echo "::error::openwrt-bandix Makefile not found at $BANDIX_MK"
  exit 1
fi

python3 - "$BANDIX_MK" <<'PY'
import hashlib, json, os, re, sys, urllib.request

mk_path = sys.argv[1]
headers = {'User-Agent': 'H5000M-Ultimate-Builder'}
token = os.environ.get('GH_TOKEN') or os.environ.get('GITHUB_TOKEN')
if token:
    headers['Authorization'] = f'Bearer {token}'

req = urllib.request.Request('https://api.github.com/repos/timsaya/bandix/releases/latest', headers=headers)
with urllib.request.urlopen(req, timeout=30) as resp:
    rel = json.loads(resp.read().decode('utf-8'))

tag = rel['tag_name']
ver = tag.lstrip('v')
asset_name = f'bandix-{ver}-aarch64-unknown-linux-musl.tar.gz'
download_url = f'https://github.com/timsaya/bandix/releases/download/v{ver}/{asset_name}'
print(f'Bandix latest release: v{ver} ({asset_name})')

req_bin = urllib.request.Request(download_url, headers=headers)
h = hashlib.sha256()
size = 0
with urllib.request.urlopen(req_bin, timeout=120) as resp:
    while True:
        chunk = resp.read(65536)
        if not chunk:
            break
        h.update(chunk)
        size += len(chunk)
sha256 = h.hexdigest()
if size < 50000:
    sys.exit(f'ERROR: bandix asset too small ({size} bytes): {download_url}')
print(f'Bandix aarch64 tarball verified: {size} bytes, sha256={sha256}')

with open(mk_path, 'r', encoding='utf-8') as f:
    src = f.read()

src, n1 = re.subn(r'^PKG_VERSION:=.*$', f'PKG_VERSION:={ver}', src, count=1, flags=re.M)
src, n2 = re.subn(r'^RUST_BANDIX_VERSION:=.*$', f'RUST_BANDIX_VERSION:={ver}', src, count=1, flags=re.M)
src, n3 = re.subn(
    r'(ifeq \(\$\(ARCH\),aarch64\)\n\s*PKG_HASH:=)[0-9a-fA-F]+',
    r'\g<1>' + sha256,
    src,
    count=1,
)
if not (n1 == 1 and n2 == 1 and n3 == 1):
    sys.exit(f'ERROR: openwrt-bandix Makefile patch mismatch (n1={n1}, n2={n2}, n3={n3})')

with open(mk_path, 'w', encoding='utf-8', newline='\n') as f:
    f.write(src)
print('openwrt-bandix/Makefile updated successfully')
PY

# ------------------------------------------------------------------------------
# 4. Fix hudra0/qosmate & hudra0/luci-app-qosmate Makefiles
# ------------------------------------------------------------------------------
echo "==> Patching hudra0/qosmate defaults (eth2 + China Mainland reflectors) & Makefile"
if [ -f "$PKG_DIR/qosmate/etc/config/qosmate" ]; then
  sed -i \
    -e "s/option enabled '1'/option enabled '0'/" \
    -e "s/option WAN 'eth1'/option WAN 'eth2'/" \
    -e "s/option ROOT_QDISC 'hfsc'/option ROOT_QDISC 'cake'/" \
    -e "s/option reflectors '[^']*'/option reflectors '223.5.5.5 119.29.29.29 180.76.76.76 223.6.6.6'/" \
    "$PKG_DIR/qosmate/etc/config/qosmate"
fi
cat > "$PKG_DIR/qosmate/Makefile" <<'EOF'
include $(TOPDIR)/rules.mk

PKG_NAME:=qosmate
PKG_VERSION:=1.6.99
PKG_RELEASE:=1

PKG_MAINTAINER:=Markus Huetter <mh@hudra.net>
PKG_LICENSE:=GPL-3.0-or-later

include $(INCLUDE_DIR)/package.mk

define Package/qosmate
  SECTION:=net
  CATEGORY:=Network
  TITLE:=QoSmate - Quality of Service management tool (full + autorate)
  DEPENDS:=+kmod-sched +ip-full +kmod-veth +tc-full +kmod-netem +kmod-sched-ctinfo +kmod-ifb +kmod-sched-cake +kmod-sched-red +jq +coreutils-sleep +fping
endef

define Package/qosmate/description
  QoSmate - Quality of Service management tool for OpenWrt (CAKE / HFSC / HTB + Autorate).
endef

define Build/Prepare
endef

define Build/Compile
endef

define Package/qosmate/conffiles
/etc/config/qosmate
/etc/qosmate.d/
endef

define Package/qosmate/install
	$(INSTALL_DIR) $(1)/etc/config
	$(INSTALL_DIR) $(1)/etc/init.d
	$(INSTALL_DIR) $(1)/etc/hotplug.d/iface
	$(INSTALL_DIR) $(1)/etc/qosmate.d
	$(INSTALL_DIR) $(1)/usr/lib/qosmate
	$(INSTALL_DIR) $(1)/usr/share/qosmate
	$(INSTALL_DIR) $(1)/usr/lib/tc

	$(INSTALL_CONF) ./etc/config/qosmate $(1)/etc/config/qosmate
	$(INSTALL_DATA) ./etc/config/qosmate $(1)/usr/share/qosmate/qosmate-defaults
	$(INSTALL_BIN) ./etc/init.d/qosmate $(1)/etc/init.d/qosmate
	$(INSTALL_BIN) ./etc/init.d/qosmate-autorate $(1)/etc/init.d/qosmate-autorate
	$(INSTALL_CONF) ./etc/hotplug.d/iface/13-qosmateHotplug $(1)/etc/hotplug.d/iface/13-qosmateHotplug
	$(INSTALL_BIN) ./etc/qosmate.sh $(1)/usr/lib/qosmate/qosmate.sh
	$(INSTALL_BIN) ./etc/qosmate-autorate.sh $(1)/usr/lib/qosmate/qosmate-autorate.sh
	$(INSTALL_BIN) ./etc/qosmate-autorate-tc.sh $(1)/usr/lib/qosmate/qosmate-autorate-tc.sh
	$(INSTALL_BIN) ./usr/lib/qosmate/*.sh $(1)/usr/lib/qosmate/
	$(INSTALL_DATA) ./usr/lib/tc/*.dist $(1)/usr/lib/tc/
endef

$(eval $(call BuildPackage,qosmate))
EOF

echo "==> Patching hudra0/luci-app-qosmate/Makefile (install luci.qosmate_stats + enable zh_Hans i18n)"
cat > "$PKG_DIR/luci-app-qosmate/Makefile" <<'EOF'
include $(TOPDIR)/rules.mk

PKG_NAME:=luci-app-qosmate
PKG_VERSION:=1.0.99
PKG_RELEASE:=1

PKG_MAINTAINER:=Markus Huetter <mh@hudra.net>
PKG_LICENSE:=GPL-3.0-or-later

LUCI_TITLE:=LuCI support for QoSmate
LUCI_DEPENDS:=+qosmate +luci-lib-jsonc +lua
LUCI_PKGARCH:=all

include $(TOPDIR)/feeds/luci/luci.mk

define Build/Compile
endef

define Package/$(PKG_NAME)/install
	$(INSTALL_DIR) $(1)/www/luci-static/resources/view/qosmate
	$(INSTALL_DIR) $(1)/usr/share/luci/menu.d
	$(INSTALL_DIR) $(1)/usr/share/rpcd/acl.d
	$(INSTALL_DIR) $(1)/usr/libexec/rpcd

	$(INSTALL_DATA) ./htdocs/luci-static/resources/view/*.js $(1)/www/luci-static/resources/view/qosmate/
	$(INSTALL_DATA) ./root/usr/share/luci/menu.d/luci-app-qosmate.json $(1)/usr/share/luci/menu.d/
	$(INSTALL_DATA) ./root/usr/share/rpcd/acl.d/luci-app-qosmate.json $(1)/usr/share/rpcd/acl.d/
	$(INSTALL_BIN) ./root/usr/libexec/rpcd/luci.qosmate $(1)/usr/libexec/rpcd/
	$(INSTALL_BIN) ./root/usr/libexec/rpcd/luci.qosmate_stats $(1)/usr/libexec/rpcd/
endef

# call BuildPackage - OpenWrt buildroot signature
$(eval $(call BuildPackage,$(PKG_NAME)))
EOF

# ------------------------------------------------------------------------------
# 5. Stage lynxthecat/adblock-lean & lynxthecat/cake-autorate into ROM files/
# ------------------------------------------------------------------------------
STAGE_TMP="$(mktemp -d)"
trap 'rm -rf "$STAGE_TMP"' EXIT

echo "==> Staging lynxthecat/adblock-lean into ROM files/"
clone_repo "lynxthecat/adblock-lean" "master" "$STAGE_TMP/adblock-lean"
mkdir -p "$WRT_DIR/files/etc/init.d" "$WRT_DIR/files/usr/lib/adblock-lean" "$WRT_DIR/files/etc/adblock-lean"
cp -f "$STAGE_TMP/adblock-lean/adblock-lean" "$WRT_DIR/files/etc/init.d/adblock-lean"
cp -f "$STAGE_TMP/adblock-lean/usr/lib/adblock-lean/abl-lib.sh" "$WRT_DIR/files/usr/lib/adblock-lean/abl-lib.sh"
cp -f "$STAGE_TMP/adblock-lean/usr/lib/adblock-lean/abl-process.sh" "$WRT_DIR/files/usr/lib/adblock-lean/abl-process.sh"
chmod 0755 "$WRT_DIR/files/etc/init.d/adblock-lean"
chmod 0644 "$WRT_DIR/files/usr/lib/adblock-lean/abl-lib.sh" "$WRT_DIR/files/usr/lib/adblock-lean/abl-process.sh"

echo "==> Staging lynxthecat/cake-autorate into ROM files/"
clone_repo "lynxthecat/cake-autorate" "master" "$STAGE_TMP/cake-autorate"
mkdir -p "$WRT_DIR/files/usr/libexec/cake-autorate" "$WRT_DIR/files/etc/cake-autorate"
cp -f "$STAGE_TMP/cake-autorate/cake-autorate.sh" "$WRT_DIR/files/usr/libexec/cake-autorate/cake-autorate.sh"
cp -f "$STAGE_TMP/cake-autorate/lib.sh" "$WRT_DIR/files/usr/libexec/cake-autorate/lib.sh"
cp -f "$STAGE_TMP/cake-autorate/defaults.sh" "$WRT_DIR/files/usr/libexec/cake-autorate/defaults.sh"
sed -e 's#%%SCRIPT_PREFIX%%#/usr/libexec/cake-autorate#g' \
    -e 's#%%CONFIG_PREFIX%%#/etc/cake-autorate#g' \
    "$STAGE_TMP/cake-autorate/launcher.sh.template" \
    > "$WRT_DIR/files/usr/libexec/cake-autorate/launcher.sh"
sed -e 's#%%SCRIPT_PREFIX%%#/usr/libexec/cake-autorate#g' \
    "$STAGE_TMP/cake-autorate/cake-autorate.template" \
    > "$WRT_DIR/files/etc/init.d/cake-autorate"
chmod 0755 "$WRT_DIR/files/usr/libexec/cake-autorate/cake-autorate.sh" \
           "$WRT_DIR/files/usr/libexec/cake-autorate/launcher.sh" \
           "$WRT_DIR/files/etc/init.d/cake-autorate"
chmod 0644 "$WRT_DIR/files/usr/libexec/cake-autorate/lib.sh" \
           "$WRT_DIR/files/usr/libexec/cake-autorate/defaults.sh"

# ------------------------------------------------------------------------------
# 6. Theme & Feed Polish (Vantage Chinese font fix + remove attendedsysupgrade)
# ------------------------------------------------------------------------------
VANTAGE_CSS="$(find "$PKG_DIR/luci-theme-vantage" -maxdepth 8 -type f -path '*/htdocs/luci-static/vantage/vantage.css' -print -quit 2>/dev/null || true)"
if [ -n "$VANTAGE_CSS" ]; then
  sed -i -e '/^\/\* progress bars: thin track/,$ { /^\.cbi-progressbar::before {/,/^}/ { s/^[[:space:]]*font: 500 var(--fs-micro)\/1\.2 var(--mono);/\tfont: inherit; line-height: normal;/; } }' "$VANTAGE_CSS" || true
  echo "Applied vantage progress-bar Chinese label font fix"
fi

# Set vantage as default LuCI theme & drop attendedsysupgrade from collections
find "$WRT_DIR/feeds/luci/collections" -type f -name 'Makefile' -exec sed -i '/attendedsysupgrade/d' {} + 2>/dev/null || true
find "$WRT_DIR/feeds/luci/collections" -type f -name 'Makefile' -exec sed -i 's/luci-theme-bootstrap/luci-theme-vantage/g' {} + 2>/dev/null || true

# Defensive fix for ImmortalWrt rust feed Makefile
RUST_MK="$(find "$WRT_DIR/feeds/packages" -maxdepth 3 -type f -wholename '*/rust/Makefile' -print -quit 2>/dev/null || true)"
if [ -f "$RUST_MK" ]; then
  sed -i 's/ci-llvm=true/ci-llvm=false/g' "$RUST_MK" || true
fi

# Record key plugin versions for GitHub Release Notes
if [ -n "${GITHUB_ENV:-}" ]; then
  {
    echo "MT5700_VER=$(sed -n 's/^PKG_VERSION:=//p' "$PKG_DIR/luci-app-mt5700/Makefile" | head -1)"
    echo "FANCONTROL_VER=$(sed -n 's/^PKG_VERSION:=//p' "$PKG_DIR/luci-app-h5000m-fancontrol/Makefile" | head -1)"
    echo "BANDIX_VER=$(sed -n 's/^PKG_VERSION:=//p' "$BANDIX_MK" | head -1)"
    echo "DAED_VER=$(sed -n 's/^PKG_VERSION:=//p' "$WRT_DIR/feeds/packages/net/daed/Makefile" | head -1)"
    echo "LUCKY_VER=$(sed -n 's/^PKG_VERSION:=//p' "$PKG_DIR/luci-app-lucky/lucky/Makefile" | head -1)"
  } >> "$GITHUB_ENV"
fi

echo "==> Stage 1 (01_prepare_packages.sh) completed cleanly!"
