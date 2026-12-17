#!/usr/bin/env bash
# Hussaria - skrypt budujący ISO (Debian 13 "trixie" + Xfce) przy użyciu live-build.
# Uruchom na Debianie/Ubuntu jako root:  sudo ./build-hussaria.sh [katalog_roboczy]
set -euo pipefail

VERSION="1.0"
CODENAME="Skrzydła"
DISTRO="trixie"
WORKDIR="${1:-hussaria-build}"

if [[ $EUID -ne 0 ]]; then
  echo "Uruchom jako root (sudo)." >&2
  exit 1
fi

if ! command -v lb >/dev/null 2>&1; then
  echo "Instaluję zależności..."
  apt-get update
  apt-get install -y live-build debootstrap squashfs-tools xorriso \
    isolinux syslinux-common grub-pc-bin grub-efi-amd64-bin mtools dosfstools
fi

mkdir -p "$WORKDIR"
cd "$WORKDIR"

lb clean --purge >/dev/null 2>&1 || true

# ---------------------------------------------------------------------------
# 1. Główna konfiguracja
# ---------------------------------------------------------------------------
lb config \
  --distribution "$DISTRO" \
  --architectures amd64 \
  --linux-flavours amd64 \
  --archive-areas "main contrib non-free-firmware" \
  --parent-archive-areas "main contrib non-free-firmware" \
  --binary-image iso-hybrid \
  --bootloaders "syslinux,grub-efi" \
  --debian-installer live \
  --debian-installer-distribution "$DISTRO" \
  --debian-installer-gui true \
  --security true \
  --updates true \
  --memtest none \
  --apt-indices false \
  --apt-recommends true \
  --firmware-chroot true \
  --image-name "hussaria" \
  --iso-application "Hussaria" \
  --iso-volume "Hussaria ${VERSION}" \
  --iso-publisher "Projekt Hussaria" \
  --bootappend-live "boot=live components quiet hostname=hussaria username=husar user-fullname=Husar locales=pl_PL.UTF-8 keyboard-layouts=pl timezone=Europe/Warsaw"

# ---------------------------------------------------------------------------
# 2. Lista pakietów
# ---------------------------------------------------------------------------
mkdir -p config/package-lists
cat > config/package-lists/hussaria.list.chroot <<'EOF'
# --- Pulpit Xfce ---
xfce4
xfce4-goodies
lightdm
lightdm-gtk-greeter
xorg
dbus-x11
librsvg2-common
gvfs
gvfs-backends
udisks2
policykit-1-gnome

# --- Sieć i dźwięk ---
network-manager
network-manager-gnome
pipewire
pipewire-pulse
wireplumber
pavucontrol

# --- Aplikacje ---
firefox-esr
firefox-esr-l10n-pl
thunar-archive-plugin
file-roller
mousepad
ristretto
evince
gnome-disk-utility
gparted

# --- Narzędzia terminalowe ---
sudo
curl
wget
git
htop
neofetch
nano
vim-tiny
bash-completion
man-db

# --- Polska lokalizacja ---
locales
console-setup
keyboard-configuration
task-polish
task-polish-desktop
fonts-dejavu
fonts-noto
EOF

# ---------------------------------------------------------------------------
# 3. Pliki dołączane do systemu (includes.chroot)
# ---------------------------------------------------------------------------
mkdir -p config/includes.chroot/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml
mkdir -p config/includes.chroot/usr/share/backgrounds
mkdir -p config/includes.chroot/usr/local/bin
mkdir -p config/includes.chroot/etc/lightdm/lightdm-gtk-greeter.conf.d

# --- Tapeta (SVG): szkarłat + białe skrzydła ---
cat > config/includes.chroot/usr/share/backgrounds/hussaria.svg <<'EOF'
<svg xmlns="http://www.w3.org/2000/svg" width="1920" height="1080" viewBox="0 0 1920 1080">
  <rect width="1920" height="1080" fill="#5c1414"/>
  <rect y="880" width="1920" height="200" fill="#4a0f0f"/>
  <g fill="#ffffff" transform="translate(960 540) scale(3.2) translate(-75 -50)">
    <path d="M75 90 L18 62 L22 54 L75 78Z"/>
    <path d="M75 78 L14 46 L20 36 L75 66Z" opacity="0.9"/>
    <path d="M75 66 L12 28 L22 16 L75 54Z" opacity="0.8"/>
    <path d="M75 54 L20 8 L34 2 L75 42Z" opacity="0.7"/>
    <path d="M75 90 L132 62 L128 54 L75 78Z"/>
    <path d="M75 78 L136 46 L130 36 L75 66Z" opacity="0.9"/>
    <path d="M75 66 L138 28 L128 16 L75 54Z" opacity="0.8"/>
    <path d="M75 54 L130 8 L116 2 L75 42Z" opacity="0.7"/>
    <circle cx="75" cy="52" r="7" fill="#c8202a"/>
  </g>
</svg>
EOF

# --- Ustawienie tapety w Xfce (kilka popularnych nazw monitorów) ---
{
  echo '<?xml version="1.0" encoding="UTF-8"?>'
  echo '<channel name="xfce4-desktop" version="1.0">'
  echo '  <property name="backdrop" type="empty">'
  echo '    <property name="screen0" type="empty">'
  for mon in monitorVirtual-1 monitor0 monitorLVDS-1 monitoreDP-1 monitorHDMI-1 monitorVGA-1; do
    cat <<EOF
      <property name="${mon}" type="empty">
        <property name="workspace0" type="empty">
          <property name="color-style" type="int" value="0"/>
          <property name="image-style" type="int" value="5"/>
          <property name="last-image" type="string" value="/usr/share/backgrounds/hussaria.svg"/>
        </property>
      </property>
EOF
  done
  echo '    </property>'
  echo '  </property>'
  echo '</channel>'
} > config/includes.chroot/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-desktop.xml

# --- Ekran logowania ---
cat > config/includes.chroot/etc/lightdm/lightdm-gtk-greeter.conf.d/50-hussaria.conf <<'EOF'
[greeter]
background=/usr/share/backgrounds/hussaria.svg
theme-name=Adwaita-dark
EOF

# --- "skrzydlo": prosta nakładka na apt ---
cat > config/includes.chroot/usr/local/bin/skrzydlo <<'EOF'
#!/usr/bin/env bash
# skrzydlo - prosty menedżer pakietów Hussarii (nakładka na apt)
set -e
cmd="${1:-help}"; shift || true
case "$cmd" in
  install|i)   sudo apt-get install "$@" ;;
  remove|r)    sudo apt-get remove "$@" ;;
  update|u)    sudo apt-get update ;;
  upgrade|up)  sudo apt-get update && sudo apt-get upgrade ;;
  search|s)    apt-cache search "$@" ;;
  info)        apt-cache show "$@" ;;
  *) cat <<USAGE
skrzydlo - menedżer pakietów Hussarii
  install|i <pakiet>   zainstaluj
  remove|r  <pakiet>   usuń
  update|u             odśwież listy
  upgrade|up           zaktualizuj system
  search|s  <fraza>    szukaj
  info <pakiet>        pokaż szczegóły
USAGE
  ;;
esac
EOF
chmod 755 config/includes.chroot/usr/local/bin/skrzydlo

# --- Własny komunikat przed logowaniem w terminalu ---
cat > config/includes.chroot/etc/issue <<EOF
Hussaria ${VERSION} "${CODENAME}" \n \l

EOF

# ---------------------------------------------------------------------------
# 4. Hook brandingowy (uruchamiany w chroot podczas budowania)
# ---------------------------------------------------------------------------
mkdir -p config/hooks/normal
cat > config/hooks/normal/0100-hussaria-branding.hook.chroot <<EOF
#!/bin/sh
set -e

# os-release: zachowujemy ID=debian dla zgodności z narzędziami
if [ -f /usr/lib/os-release ]; then
  sed -i \\
    -e 's/^PRETTY_NAME=.*/PRETTY_NAME="Hussaria ${VERSION} (${CODENAME})"/' \\
    -e 's/^NAME=.*/NAME="Hussaria"/' \\
    -e 's/^VERSION_CODENAME=.*/VERSION_CODENAME=${DISTRO}/' \\
    /usr/lib/os-release
  grep -q '^ID_LIKE=' /usr/lib/os-release || echo 'ID_LIKE=debian' >> /usr/lib/os-release
  grep -q '^HOME_URL=' /usr/lib/os-release || echo 'HOME_URL="https://example.org/hussaria"' >> /usr/lib/os-release
fi

# Domyślny edytor i wygoda
update-alternatives --set editor /bin/nano 2>/dev/null || true

# Polskie ustawienia regionalne
sed -i 's/^# *pl_PL.UTF-8 UTF-8/pl_PL.UTF-8 UTF-8/' /etc/locale.gen
locale-gen
update-locale LANG=pl_PL.UTF-8

# Włącz NetworkManager i LightDM
systemctl enable NetworkManager 2>/dev/null || true
systemctl enable lightdm 2>/dev/null || true
EOF
chmod 755 config/hooks/normal/0100-hussaria-branding.hook.chroot

# ---------------------------------------------------------------------------
# 5. Budowanie
# ---------------------------------------------------------------------------
echo "Start budowania Hussarii ${VERSION} (${CODENAME}). To potrwa 30-60 minut..."
lb build 2>&1 | tee build.log

ISO="$(ls -1 ./*.iso 2>/dev/null | head -n1 || true)"
if [[ -n "$ISO" ]]; then
  FINAL="hussaria-${VERSION}-amd64.iso"
  mv "$ISO" "$FINAL"
  sha256sum "$FINAL" > "${FINAL}.sha256"
  echo
  echo "Gotowe: $(pwd)/${FINAL}"
  echo "Test w QEMU:"
  echo "  qemu-system-x86_64 -enable-kvm -m 4096 -cdrom ${FINAL} -boot d"
else
  echo "Nie znaleziono pliku ISO - sprawdź build.log." >&2
  exit 1
fi
