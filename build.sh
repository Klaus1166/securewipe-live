#!/usr/bin/env bash
# =============================================================================
# SecureWipe Live - baut ein schlankes Debian-13-Live-ISO (Openbox) mit
# SecureWipe (https://github.com/Grujowmi/SecureWipe), das nach dem Booten
# automatisch die SecureWipe-GUI startet.
#
# Voraussetzungen: Debian 12/13 oder Ubuntu 22.04+ (auch in einer VM/WSL2),
#                  root-Rechte, Internet, ca. 6 GB freier Platz.
# Aufruf:          sudo ./build.sh
# Ergebnis:        build/live-image-amd64.hybrid.iso  (-> securewipe-live.iso)
#
# Optional:        SW_REF=<tag|commit> sudo -E ./build.sh   (SecureWipe-Version fixieren)
# =============================================================================
set -euo pipefail

SW_REPO="https://github.com/Grujowmi/SecureWipe.git"
SW_REF="${SW_REF:-}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK="${WORK:-$HERE/build}"

[[ $EUID -eq 0 ]] || { echo "Bitte als root starten:  sudo ./build.sh"; exit 1; }
command -v apt-get >/dev/null || { echo "Dieses Skript braucht ein Debian/Ubuntu-System."; exit 1; }

echo "==> Build-Werkzeuge installieren"
apt-get update -qq
apt-get install -y live-build git debootstrap xorriso squashfs-tools \
                   ca-certificates debian-archive-keyring

# Aeltere debootstrap-Versionen (z. B. Ubuntu) kennen "trixie" evtl. noch nicht
if [[ ! -e /usr/share/debootstrap/scripts/trixie ]]; then
    ln -s sid /usr/share/debootstrap/scripts/trixie
fi

mkdir -p "$WORK"
cd "$WORK"
lb clean --purge >/dev/null 2>&1 || true
rm -rf config auto

echo "==> live-build konfigurieren"
lb config \
    --distribution trixie \
    --architectures amd64 \
    --archive-areas "main non-free-firmware" \
    --binary-images iso-hybrid \
    --bootloaders "syslinux,grub-efi" \
    --debian-installer none \
    --memtest none \
    --apt-recommends false \
    --iso-volume "SecureWipe-Live" \
    --iso-application "SecureWipe Live" \
    --bootappend-live "boot=live components quiet locales=en_US.UTF-8 keyboard-layouts=de timezone=Europe/Berlin"

# ---------------------------------------------------------------- Pakete ----
mkdir -p config/package-lists
cat > config/package-lists/securewipe.list.chroot <<'EOF'
# Basis / X11 / Fenster
xserver-xorg-core
xserver-xorg-input-libinput
xserver-xorg-video-all
xinit
x11-xserver-utils
openbox
xterm
fonts-dejavu-core
# Dateimanager zum Einbinden des Zertifikat-USB-Sticks
pcmanfm
udisks2
gvfs
polkitd
sudo
dbus
dbus-x11
# Python + GUI-Grundlage fuer SecureWipe
python3
python3-tk
python3-venv
python3-pip
ca-certificates
# Loesch- und Diagnosewerkzeuge
hdparm
nvme-cli
smartmontools
sg3-utils
util-linux
nwipe
pciutils
usbutils
# Dateisysteme (zum Formatieren des Zertifikat-Sticks)
dosfstools
exfatprogs
e2fsprogs
ntfs-3g
# Tastatur / Locale
locales
console-setup
keyboard-configuration
EOF

# --------------------------------------------------------- SecureWipe laden --
echo "==> SecureWipe herunterladen"
APP="config/includes.chroot_after_packages/opt/securewipe/app"
mkdir -p "$(dirname "$APP")"
git clone "$SW_REPO" "$APP"
if [[ -n "$SW_REF" ]]; then git -C "$APP" checkout "$SW_REF"; fi
echo "SecureWipe-Stand: $(git -C "$APP" rev-parse --short HEAD)"
rm -rf "$APP/.git"

# ------------------------------------------------------------ Systemdateien --
INC="config/includes.chroot_after_packages"
mkdir -p "$INC/opt/securewipe" "$INC/root/.config/openbox" \
         "$INC/etc/systemd/system"

# Startskript fuer SecureWipe
cat > "$INC/opt/securewipe/run.sh" <<'EOF'
#!/bin/sh
export LANG=en_US.UTF-8
cd /opt/securewipe/app || exit 1
exec /opt/securewipe/venv/bin/python securewipe.py --gui
EOF

# X-Server direkt per systemd-Service auf tty1 starten (kein Login noetig)
cat > "$INC/etc/systemd/system/securewipe-x.service" <<'EOF'
[Unit]
Description=SecureWipe X session
After=systemd-user-sessions.service dbus.service
Conflicts=getty@tty1.service
After=getty@tty1.service

[Service]
User=root
WorkingDirectory=/root
Environment=HOME=/root
Environment=XDG_RUNTIME_DIR=/run/securewipe
RuntimeDirectory=securewipe
RuntimeDirectoryMode=0700
StandardInput=tty
StandardOutput=journal
StandardError=journal
TTYPath=/dev/tty1
TTYReset=yes
TTYVHangup=yes
TTYVTDisallocate=yes
ExecStart=/usr/bin/xinit /root/.xinitrc -- /usr/bin/Xorg :0 vt1 -nolisten tcp
Restart=always
RestartSec=2

[Install]
WantedBy=multi-user.target
EOF

# X-Sitzung: Openbox + SecureWipe; danach bleibt ein Terminal offen
cat > "$INC/root/.xinitrc" <<'EOF'
#!/bin/sh
eval "$(dbus-launch --sh-syntax)"
export DBUS_SESSION_BUS_ADDRESS
xset s off -dpms
xsetroot -solid '#1e1f22'
openbox &
sleep 1
/opt/securewipe/run.sh
exec xterm
EOF

# Rechtsklick-Menue
cat > "$INC/root/.config/openbox/menu.xml" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<openbox_menu xmlns="http://openbox.org/3.4/menu">
  <menu id="root-menu" label="SecureWipe Live">
    <item label="SecureWipe starten">
      <action name="Execute"><command>/opt/securewipe/run.sh</command></action>
    </item>
    <item label="Dateimanager (USB-Stick einbinden)">
      <action name="Execute"><command>pcmanfm</command></action>
    </item>
    <item label="Terminal">
      <action name="Execute"><command>xterm</command></action>
    </item>
    <separator/>
    <item label="Neustart">
      <action name="Execute"><command>systemctl reboot</command></action>
    </item>
    <item label="Herunterfahren">
      <action name="Execute"><command>systemctl poweroff</command></action>
    </item>
  </menu>
</openbox_menu>
EOF

# ------------------------------------------------------------------- Hook ---
mkdir -p config/hooks/live
cat > config/hooks/live/0100-securewipe.hook.chroot <<'EOF'
#!/bin/sh
set -e
python3 -m venv --system-site-packages /opt/securewipe/venv
/opt/securewipe/venv/bin/pip install --no-cache-dir -r /opt/securewipe/app/requirements.txt
chmod +x /opt/securewipe/run.sh /root/.xinitrc
systemctl enable securewipe-x.service
systemctl mask getty@tty1.service
rm -rf /root/.cache /var/cache/apt/archives/*.deb
EOF
chmod +x config/hooks/live/0100-securewipe.hook.chroot

# ------------------------------------------------------------------ Build ---
echo "==> ISO bauen (dauert je nach Verbindung 10-30 Minuten)"
lb build 2>&1 | tee build.log

ISO="$(ls -1 ./*.iso 2>/dev/null | head -n1 || true)"
if [[ -n "$ISO" ]]; then
    cp "$ISO" "$HERE/securewipe-live.iso"
    sha256sum "$HERE/securewipe-live.iso" | tee "$HERE/securewipe-live.iso.sha256"
    echo
    echo "Fertig: $HERE/securewipe-live.iso"
    echo "Auf Stick schreiben mit Ventoy, Rufus (DD-Modus) oder balenaEtcher."
else
    echo "Kein ISO gefunden - siehe $WORK/build.log"; exit 1
fi
