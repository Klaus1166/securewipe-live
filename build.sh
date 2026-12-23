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
                   ca-certificates debian-archive-keyring python3 python3-pil fonts-dejavu-core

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
feh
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

# ------------------------------------------- Deutsch + FIEGE-Farben einbauen --
echo "==> SecureWipe anpassen (Deutsch, Rot/Anthrazit)"
TOOLS="$WORK/_tools"
mkdir -p "$TOOLS"
cat > "$TOOLS/de.json" <<'JSONEOF'
{
  "lang_name": "Deutsch",
  "app_title": "SecureWipe — Sicheres Löschen von Datenträgern",
  "app_subtitle": "ANSSI-konform · NIST SP 800-88 · GPL v3",
  "menu_lang_title": "Sprachauswahl / Language selection",
  "menu_lang_detected": "Erkannte Sprache: [bold cyan]{lang}[/bold cyan]",
  "menu_lang_confirm": "Bestätigen? ([bold green]J[/bold green]/n)",
  "menu_lang_choose": "Sprache wählen",
  "menu_lang_opt_fr": "Deutsch",
  "menu_lang_opt_en": "English",
  "prompt_operator_title": "Identifikation des Bedieners",
  "prompt_operator_name": "Vollständiger Name des Bedieners",
  "prompt_operator_org": "Organisation / Firma",
  "prompt_operator_empty": "[red]Dieses Feld ist erforderlich.[/red]",
  "err_not_root": "[bold red]FEHLER:[/bold red] SecureWipe muss mit Administratorrechten gestartet werden.\n  → Linux: [bold]sudo python3 securewipe.py[/bold]\n  → Windows: Rechtsklick → Als Administrator ausführen",
  "err_os_unsupported": "[bold red]FEHLER:[/bold red] Nicht unterstütztes Betriebssystem: {os}",
  "disk_title": "Erkennung der Datenträger",
  "disk_scanning": "Datenträger werden gesucht...",
  "disk_none_found": "[red]Keine Datenträger gefunden.[/red]",
  "disk_select": "Zu löschenden Datenträger auswählen",
  "disk_col_num": "#",
  "disk_col_dev": "Gerät",
  "disk_col_model": "Modell",
  "disk_col_serial": "Seriennummer",
  "disk_col_type": "Typ",
  "disk_col_size": "Kapazität",
  "disk_col_enc": "Verschlüsselung",
  "disk_system_warning": "[bold red]⚠ SYSTEMDATENTRÄGER[/bold red]",
  "disk_system_blocked": "[bold red]FEHLER:[/bold red] Der Datenträger [bold]{dev}[/bold] ist der aktive Systemdatenträger.\nEr kann nicht aus dem laufenden Betriebssystem gelöscht werden.\n[yellow]→ Verwenden Sie einen Live-USB-Stick, um den Systemdatenträger zu löschen.[/yellow]",
  "disk_invalid_choice": "[red]Ungültige Auswahl. Geben Sie eine Zahl zwischen 1 und {max} ein.[/red]",
  "disk_type_hdd": "HDD (magnetisch)",
  "disk_type_ssd": "SSD (Flash)",
  "disk_type_nvme": "NVMe (Flash)",
  "disk_type_unknown": "Unbekannt",
  "disk_enc_bitlocker": "BitLocker",
  "disk_enc_luks": "LUKS",
  "disk_enc_sed": "SED",
  "disk_enc_none": "Keine",
  "wipe_mode_title": "Auswahl der Löschmethode",
  "wipe_mode_ssd_info": "[yellow]ℹ Flash-/NVMe-Speicher erkannt.[/yellow] Überschreibverfahren sind bei diesem Medientyp [bold red]unwirksam[/bold red].\nEs werden nur kompatible Methoden angezeigt.",
  "wipe_mode_crypto_info": "[bold green]✓ Verschlüsselung erkannt ({enc}).[/bold green] [bold]Kryptografisches Löschen[/bold] wird empfohlen:\nDer Schlüssel wird vernichtet, die Daten sind sofort unzugänglich.",
  "wipe_m1_name": "ANSSI Stufe 1",
  "wipe_m1_desc": "1 Durchgang mit Nullen + Verifikation. Nur für interne Weitergabe.",
  "wipe_m1_compat": "Nur HDD",
  "wipe_m2_name": "ANSSI Stufe 2 / NIST Clear",
  "wipe_m2_desc": "1 Durchgang mit Zufallsdaten + Verifikation (10 % oder benutzerdefiniert).",
  "wipe_m2_compat": "Nur HDD",
  "wipe_m3_name": "NIST Purge — Secure Erase",
  "wipe_m3_desc": "ATA Secure Erase / NVMe-Format-Befehl der Firmware. Höchste Sicherheitsstufe.",
  "wipe_m3_compat": "HDD + SSD + NVMe",
  "wipe_m4_name": "Kryptografisches Löschen (Crypto Erase)",
  "wipe_m4_desc": "Vernichtung des Verschlüsselungsschlüssels. Daten sind sofort unzugänglich.",
  "wipe_m4_compat": "LUKS / BitLocker / SED",
  "wipe_m5_name": "Benutzerdefiniert (mehrere Durchgänge)",
  "wipe_m5_desc": "Frei wählbare Anzahl N an Durchgängen. Hinweis: Mehr als 1 Durchgang bringt bei modernen Datenträgern keinen Vorteil.",
  "wipe_m5_compat": "Nur HDD",
  "wipe_m5_warn": "[yellow]⚠  WARNUNG:[/yellow] Mehrere Durchgänge verbessern die Sicherheit bei modernen Datenträgern nicht\n(hohe Aufzeichnungsdichte). Dieser Modus existiert für dokumentierte Compliance-Vorgaben.",
  "wipe_m5_passes": "Anzahl der Durchgänge (2-7)",
  "wipe_m5_passes_invalid": "[red]Ungültiger Wert. Geben Sie eine Zahl zwischen 2 und 7 ein.[/red]",
  "verify_title": "Verifikationsgrad nach dem Löschen",
  "verify_opt1": "10 % (empfohlener Standard) — Stichprobe",
  "verify_opt2": "Benutzerdefiniert — Prozentwert eingeben",
  "verify_custom_prompt": "Verifikation in Prozent (1-100)",
  "verify_custom_invalid": "[red]Ungültiger Wert. Geben Sie eine ganze Zahl zwischen 1 und 100 ein.[/red]",
  "confirm_title": "⚠  ABSCHLIESSENDE BESTÄTIGUNG",
  "confirm_line1": "Sie sind dabei, das folgende Gerät [bold red]UNWIDERRUFLICH[/bold red] zu löschen:",
  "confirm_disk": "  Gerät      : [bold]{dev}[/bold] — {model} ({serial})",
  "confirm_size": "  Kapazität  : {size}",
  "confirm_method": "  Methode    : [bold]{method}[/bold]",
  "confirm_warn": "[bold red]DIESER VORGANG IST ENDGÜLTIG. EINE WIEDERHERSTELLUNG IST NICHT MÖGLICH.[/bold red]",
  "confirm_prompt": "Geben Sie [bold red]LÖSCHEN[/bold red] ein, um fortzufahren (oder Enter zum Abbrechen)",
  "confirm_word": "LÖSCHEN",
  "confirm_abort": "[yellow]Vorgang abgebrochen.[/yellow]",
  "wipe_starting": "Löschvorgang startet...",
  "wipe_progress_label": "Löschen",
  "wipe_verify_label": "Verifizieren",
  "wipe_success": "[bold green]✓ Löschvorgang erfolgreich abgeschlossen.[/bold green]",
  "wipe_failed": "[bold red]✗ Fehler beim Löschen: {error}[/bold red]",
  "wipe_verify_success": "[bold green]✓ Verifikation bestanden ({pct} % der Sektoren geprüft).[/bold green]",
  "wipe_verify_failed": "[bold red]✗ Verifikation fehlgeschlagen — Restdaten erkannt.[/bold red]",
  "cert_title": "Zertifikat erstellen",
  "cert_output_prompt": "Zielordner für das Zertifikat",
  "cert_output_default": "(Enter = Skriptverzeichnis)",
  "cert_generating": "PDF-Zertifikat wird erstellt...",
  "cert_success": "[bold green]✓ Zertifikat erstellt:[/bold green] {path}",
  "cert_log_success": "[green]✓ Rohprotokoll:[/green] {path}",
  "session_another": "Weiteren Datenträger löschen? ([bold green]J[/bold green]/n)",
  "session_goodbye": "[bold cyan]SecureWipe beendet. Auf Wiedersehen.[/bold cyan]",
  "report_id": "Berichts-ID",
  "report_date": "Datum / Uhrzeit",
  "report_operator": "Bediener",
  "report_org": "Organisation",
  "report_machine": "Rechner",
  "report_os": "Betriebssystem",
  "report_device": "Gerät",
  "report_model": "Modell",
  "report_serial": "Seriennummer",
  "report_type": "Typ",
  "report_size": "Kapazität",
  "report_encryption": "Erkannte Verschlüsselung",
  "report_method": "Methode",
  "report_standard": "Standard",
  "report_passes": "Durchgänge",
  "report_verify_pct": "Verifikation",
  "report_result": "Ergebnis",
  "report_duration": "Dauer",
  "report_sha256": "SHA-256 des Zertifikats",
  "report_success": "ERFOLGREICH",
  "report_failure": "FEHLGESCHLAGEN",
  "report_certified": "ZERTIFIZIERT — NICHT FÄLSCHEN",
  "report_title_main": "ZERTIFIKAT ÜBER SICHERES LÖSCHEN",
  "report_section_context": "AUSFÜHRUNGSKONTEXT",
  "report_section_support": "GELÖSCHTER DATENTRÄGER",
  "report_section_method": "LÖSCHMETHODE",
  "report_section_integrity": "INTEGRITÄT DES ZERTIFIKATS",
  "cert_qr_note": "Dieser QR-Code enthält die Berichts-ID, die Seriennummer des Geräts und den SHA-256 des Zertifikats. Er kann offline mit jedem gängigen QR-Leser geprüft werden.",
  "verify_too_small": "Verifikation übersprungen (Datenträger zu klein).",
  "verify_detail_zeros": "{n} Blöcke geprüft — alle Nullen.",
  "verify_detail_write": "{n} Blöcke geprüft — Schreibvorgang bestätigt.",
  "verify_detail_fail": "{n}/{total} Blöcke ungleich Null erkannt.",
  "verify_detail_rand": "Alle Blöcke sind Null — Zufallsschreibvorgang möglicherweise fehlgeschlagen.",
  "verify_perm_denied": "Zugriff bei der Verifikation verweigert.",
  "wipe_pass_label": "Durchgang",
  "nist_unavailable": "NICHT VERFÜGBAR (USB/Wechseldatenträger)",
  "nist_unavailable_desc": "USB-SATA-Bridge ist mit ATA Secure Erase nicht kompatibel.",
  "removable_warning": "Wechsel-/USB-Datenträger erkannt",
  "removable_nist_msg1": "NIST Purge ist nicht verfügbar: Die USB-SATA-Bridge blockiert ATA-Security-Befehle.",
  "removable_nist_msg2": "Verwenden Sie stattdessen ANSSI Stufe 2 (direktes Schreiben).",
  "nist_blocked_err": "NIST Purge ist auf Wechsel-/USB-Datenträgern nicht verfügbar.\nDie USB-SATA-Bridge blockiert ATA-Security-Befehle.\n→ Verwenden Sie stattdessen ANSSI Stufe 2 (direktes Schreiben).",
  "confirm_vol_warning": "⚠  Laufwerke, die getrennt werden: {letters}",
  "confirm_vol_close": "Schließen Sie vor der Bestätigung alle geöffneten Dateien auf diesen Laufwerken.",
  "confirm_vol_isolated": "Nur diese Laufwerke sind betroffen — Ihre übrigen Datenträger bleiben unberührt.",
  "wipe_vol_locked_fail": "Laufwerke, die nicht gesperrt werden konnten: {letters}",
  "wipe_vol_close_hint": "Schließen Sie geöffnete Dateien auf diesen Laufwerken, falls das Schreiben fehlschlägt.",
  "wipe_access_denied": "Zugriff verweigert (Code 5) auf {device}.\n  → Schließen Sie alle geöffneten Dateien auf: {letters}\n  → Oder trennen Sie das Laufwerk in der Datenträgerverwaltung.",
  "nav_back": "Zurück",
  "nav_next": "Weiter",
  "nav_wipe": "LÖSCHEN",
  "step1_label": "Bediener",
  "step2_label": "Datenträger",
  "step3_label": "Methode",
  "step4_label": "Löschen"
}
JSONEOF
cat > "$TOOLS/patch_securewipe.py" <<'PYEOF'
#!/usr/bin/env python3
"""Passt SecureWipe fuer das Live-Image an: Deutsch (im 'fr'-Slot) und Rot/Anthrazit-Theme."""
import re, sys, shutil
from pathlib import Path

app = Path(sys.argv[1])
de_json = Path(sys.argv[2])
missing = []

def sub(rel, pairs):
    p = app / rel
    s = p.read_text(encoding="utf-8")
    for old, new in pairs:
        if old not in s:
            missing.append(f"{rel}: {old[:60]!r}")
            continue
        s = s.replace(old, new)
    p.write_text(s, encoding="utf-8")

# Deutsche Texte ersetzen die franzoesische Sprachdatei (Slot "fr" = Deutsch)
shutil.copy(de_json, app / "i18n" / "fr.json")

sub("securewipe.py", [
    ("lang = _detect_system_lang()", 'lang = "fr"  # Slot "fr" enthaelt die deutschen Texte'),
])

s = (app / "gui/app.py").read_text(encoding="utf-8")
s = s.replace('"FR"', '"DE"')
(app / "gui/app.py").write_text(s, encoding="utf-8")
sub("gui/app.py", [
    ('text="Suivant →"', 'text="Weiter →"'),
    ("f\"Tapez  {t('confirm_word')}  pour confirmer :\"", "f\"Geben Sie  {t('confirm_word')}  zur Bestätigung ein :\""),
    ("f\"Tapez exactement :  {t('confirm_word')}\"", "f\"Bitte genau eingeben :  {t('confirm_word')}\""),
    ('text="Annuler"', 'text="Abbrechen"'),
])

s = (app / "gui/steps/step1_operator.py").read_text(encoding="utf-8")
s = s.replace('"Français"', '"Deutsch"')
(app / "gui/steps/step1_operator.py").write_text(s, encoding="utf-8")
sub("gui/steps/step1_operator.py", [
    ('"Renseignez vos informations avant de commencer."', '"Bitte geben Sie Ihre Angaben ein, bevor Sie beginnen."'),
    ('"Ex : Pierre Antoine"', '"z. B. Max Mustermann"'),
    ('"Langue / Language"', '"Sprache / Language"'),
    ('"Ce champ est obligatoire."', '"Dieses Feld ist erforderlich."'),
])

sub("gui/steps/step2_disk.py", [
    ('"↻  Actualiser"', '"↻  Aktualisieren"'),
    ('f"{n} disque(s) détecté(s)"', 'f"{n} Datenträger erkannt"'),
    ('est le disque système — impossible de l\'effacer depuis l\'OS actif.', 'ist der Systemdatenträger — er kann aus dem laufenden System nicht gelöscht werden.'),
    ('"Sélectionnez un disque avant de continuer."', '"Bitte wählen Sie vor dem Fortfahren einen Datenträger aus."'),
])

sub("gui/steps/step3_method.py", [
    (' — NIST Purge indisponible', ' — NIST Purge nicht verfügbar'),
    ('"Sélectionnez une méthode."', '"Bitte wählen Sie eine Methode aus."'),
    ('text="3 passes"', 'text="3 Durchgänge"'),
    ('} passes"', '} Durchgänge"'),
])

sub("gui/steps/step4_wipe.py", [
    ('"📄  Certificat PDF"', '"📄  PDF-Zertifikat"'),
    ('"🔄  Autre disque"', '"🔄  Weiterer Datenträger"'),
    ('"✕  Quitter"', '"✕  Beenden"'),
    ('"✓ Terminé"', '"✓ Fertig"'),
    ('✓ Vérification OK', '✓ Verifikation OK'),
    ('✗ Vérification échouée', '✗ Verifikation fehlgeschlagen'),
    ('✓ Effacement réussi', '✓ Löschen erfolgreich'),
    ('✗ Échec :', '✗ Fehlgeschlagen :'),
    ('"Enregistrer le certificat"', '"Zertifikat speichern"'),
    ('"Tous les fichiers"', '"Alle Dateien"'),
    ('✓ Certificat enregistré :', '✓ Zertifikat gespeichert :'),
    ('✗ Erreur :', '✗ Fehler :'),
    ('/{total} blocs', '/{total} Blöcke'),
])

sub("cert/generator.py", [
    ('Généré par SecureWipe', 'Erstellt von SecureWipe'),
    ('Effacement sécurisé', 'Sicheres Löschen'),
])

sub("core/wipe_engine.py", [
    ('"1 passe (zéros)"', '"1 Durchgang (Nullen)"'),
    ('"1 passe (aléatoire)"', '"1 Durchgang (Zufall)"'),
    ('passes (alternance zéros/aléatoire)', 'Durchgänge (abwechselnd Nullen/Zufall)'),
    ('"Permission refusée — root requis."', '"Zugriff verweigert — Root-Rechte erforderlich."'),
    ('Impossible de définir le mot de passe ATA :', 'ATA-Passwort konnte nicht gesetzt werden :'),
    ('ATA Secure Erase échoué :', 'ATA Secure Erase fehlgeschlagen :'),
    ('NVMe Format échoué :', 'NVMe Format fehlgeschlagen :'),
    ('"Type de disque non supporté pour NIST Purge."', '"Datenträgertyp wird von NIST Purge nicht unterstützt."'),
])

sub("core/crypto_detect.py", [
    ('"⚠ Le disque SED est en état \'frozen\' (verrouillé par le BIOS/UEFI).\\n"', '"⚠ Der Datenträger ist im Zustand \'frozen\' (vom BIOS/UEFI gesperrt).\\n"'),
    ('"  → Débranchez et rebranchez le disque à chaud (hot-plug SATA),\\n"', '"  → Datenträger im laufenden Betrieb ab- und wieder anstecken (SATA-Hotplug),\\n"'),
    ('"    ou redémarrez depuis un LiveUSB sans suspension SED,\\n"', '"    oder das System neu starten (ggf. kurz in den Ruhezustand versetzen und aufwecken),\\n"'),
    ('"    puis relancez SecureWipe."', '"    und SecureWipe danach erneut starten."'),
    ('"ATA Secure Erase disponible après déblocage du frozen."', '"ATA Secure Erase nach Aufhebung des Frozen-Status verfügbar."'),
    ('Durée estimée :', 'Geschätzte Dauer :'),
    ('"nvme format avec Cryptographic Erase. Données inaccessibles instantanément."', '"nvme format mit Cryptographic Erase. Daten sind sofort unzugänglich."'),
    ('"Crypto Erase — Désactivation BitLocker"', '"Crypto Erase — BitLocker deaktivieren"'),
    ('Désactive BitLocker ({pct}% chiffré) puis formate le disque. ', 'Deaktiviert BitLocker ({pct} % verschlüsselt) und formatiert dann den Datenträger. '),
    ('"Clé AES détruite, données inaccessibles."', '"AES-Schlüssel vernichtet, Daten unzugänglich."'),
    ('Destruction de la clé maître', 'Vernichtung des Master-Schlüssels'),
    ('"Les données deviennent inaccessibles instantanément."', '"Die Daten sind sofort unzugänglich."'),
])

# Farben: FIEGE-Palette (Rot/Anthrazit) statt Marineblau
colors = {
    "BG_DARK": "#1b1b1d", "BG_CARD": "#2a2a2d", "BG_INPUT": "#363639", "BG_HOVER": "#434347",
    "BLUE_PRIMARY": "#c8102e", "BLUE_LIGHT": "#e2364d", "BLUE_DARK": "#7d0a1d",
    "CYAN": "#ff9aa6", "RED_DANGER": "#ff5c5c", "RED_LIGHT": "#ff8080",
    "TEXT_PRIMARY": "#f2f2f3", "TEXT_SECOND": "#b5b5bb", "TEXT_DIM": "#76767d",
    "BORDER": "#4b4b51", "SEPARATOR": "#3c3c41", "STEP_PENDING": "#434347",
}
p = app / "gui/theme.py"
s = p.read_text(encoding="utf-8")
for name, val in colors.items():
    s, n = re.subn(rf'^({name}\s*=\s*)"#[0-9a-fA-F]{{6}}"', rf'\g<1>"{val}"', s, flags=re.M)
    if n == 0:
        missing.append(f"gui/theme.py: {name}")
p.write_text(s, encoding="utf-8")

if missing:
    print("WARNUNG: folgende Stellen wurden nicht gefunden (SecureWipe geaendert?):")
    for m in missing:
        print("  -", m)
else:
    print("Alle Anpassungen angewendet.")
PYEOF
cat > "$TOOLS/make_background.py" <<'PYEOF'
#!/usr/bin/env python3
"""Erzeugt einen Hintergrund in Rot/Anthrazit (ohne Logo). Aufruf: make_background.py <ziel.png>"""
import sys
from PIL import Image, ImageDraw, ImageFont

W, H = 1920, 1080
RED = (200, 16, 46)
img = Image.new("RGB", (W, H))
px = img.load()
for y in range(H):                      # dezenter Verlauf Anthrazit
    c = int(40 - 16 * y / H)
    for x in range(W):
        px[x, y] = (c, c, c + 2)
d = ImageDraw.Draw(img)
d.rectangle([0, 0, 28, H], fill=RED)    # roter Balken links
d.rectangle([28, H - 10, W, H], fill=RED)  # roter Streifen unten

def font(size, bold=False):
    name = "DejaVuSans-Bold.ttf" if bold else "DejaVuSans.ttf"
    for base in ("/usr/share/fonts/truetype/dejavu/", ""):
        try:
            return ImageFont.truetype(base + name, size)
        except OSError:
            pass
    return ImageFont.load_default()

d.text((90, H - 190), "Datenträger sicher löschen", font=font(54, True), fill=(240, 240, 242))
d.text((90, H - 120), "FIEGE Logistik Stiftung  ·  IT-Fieldservice-Central", font=font(30), fill=(185, 185, 190))
img.save(sys.argv[1])
PYEOF
python3 "$TOOLS/patch_securewipe.py" "$APP" "$TOOLS/de.json"
python3 -m py_compile "$APP/securewipe.py" "$APP"/gui/*.py "$APP"/gui/steps/*.py "$APP"/core/*.py "$APP"/cert/*.py
find "$APP" -name __pycache__ -type d -prune -exec rm -rf {} +

# Hintergrundbild: eigenes background.png im Repository hat Vorrang
mkdir -p "config/includes.chroot_after_packages/opt/securewipe"
if [[ -f "$HERE/background.png" ]]; then
    cp "$HERE/background.png" "config/includes.chroot_after_packages/opt/securewipe/background.png"
else
    python3 "$TOOLS/make_background.py" "config/includes.chroot_after_packages/opt/securewipe/background.png"
fi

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
xsetroot -solid '#1b1b1d'
feh --bg-fill /opt/securewipe/background.png 2>/dev/null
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
