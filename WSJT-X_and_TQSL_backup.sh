#!/bin/bash

# ============================================================
# WSJT-X_and_TQSL_backup.sh
#
# WSJT-X and TQSL backup script for macOS. Don Montalvo
#
# Version 1.0 | 2026-11-23 | Initial release.
# Version 1.1 | 2026-11-27 | Relocate and retain TQSL backup source.
# Version 1.2 | 2026-11-27 | Automatically refresh TQSL backup.
# Version 1.3 | 2026-11-27 | Show a visual TQSL startup progress bar.
# ============================================================
#
# This script performs the following tasks:
#
# 1. Prompts the user to quit WSJT-X and TQSL before proceeding.
# 2. Creates a date-stamped backup folder if one does not exist.
# 3. Backs up WSJT-X preferences and configuration files.
# 4. Backs up WSJT-X QSO logs and application data.
# 5. Deletes old tqslconfig*.tbk files in the backup root,
#    launches TQSL, gracefully quits it, and waits for a fresh
#    configuration backup. The backup includes:
#      - Callsign certificate
#      - Private key
#      - Station locations
#      - Previously signed QSO records
#      - Application preferences
# 6. Creates a uniquely timestamped compressed ZIP archive.
# 7. Restricts archive permissions to protect sensitive data.
# 8. Verifies the integrity of the ZIP archive.
# 9. Displays the backup status, archive location and size.
# 10. Automatically removes temporary working files.
# 11. Checks the archived TQSL backup and retains the source file.
#
# Permanent backup destination:
# ~/Desktop/WSJT-X_config/wsjtx_log_backups/YYYY-MM-DD/
#
# Permanent TQSL backup source:
# ~/Desktop/WSJT-X_config/wsjtx_log_backups/tqslconfig.tbk
#
# ------------------------------------------------------------
# Initial TQSL backup setup (one-time configuration):
# ------------------------------------------------------------
#
# Ensure ~/Desktop/WSJT-X_config/wsjtx_log_backups/ exists
# before configuring TQSL (create it in Finder if needed).
#
# 1. Open TQSL.
# 2. Navigate to TQSL > Preferences > Options.
# 3. Enable "Allow automatic configuration backup".
# 4. Set "Backup File Folder" to:
#    ~/Desktop/WSJT-X_config/wsjtx_log_backups/
# 5. Click OK to save the preferences.
# 6. Quit TQSL using Command-Q.
# 7. Verify that ~/Desktop/WSJT-X_config/wsjtx_log_backups/tqslconfig.tbk has been created.
#
# If the automatic backup file is not created:
#
# 1. Open TQSL.
# 2. Select File > Backup Station Locations,
#    Certificates, and Preferences.
# 3. Save the file as ~/Desktop/WSJT-X_config/wsjtx_log_backups/tqslconfig.tbk.
#
# The script refreshes tqslconfig.tbk on every run.
# Old matching .tbk files in the backup root are deleted before
# TQSL is launched. The newly created file is retained until
# the next run. Dated ZIP archives are not deleted.
# If automatic backup fails, check TQSL preferences and rerun.
#
# ------------------------------------------------------------
# Recommended usage:
# ------------------------------------------------------------
#
# 1. Finish your FT8 session.
# 2. Upload your QSOs to LoTW using TQSL.
# 3. Run this script.
# 4. Quit WSJT-X and TQSL when prompted.
# 5. Press Return to proceed with the backup.
# 6. TQSL is automatically launched and quit to refresh its backup.
#
# Multiple backups per day are supported.
# Previous ZIP backups are retained.
#
# Security:
# TQSL backups contain sensitive certificate and private key
# information. ZIP archives are access-restricted but are
# not encrypted. The retained TQSL backup is restricted to
# its owner (permissions 600) when included in the archive.
#
# ============================================================

set -euo pipefail
umask 077

# Step 1: Prompt before starting backup
echo ""
echo "Before starting the backup:"
echo "  1. Quit WSJT-X (Command-Q)."
echo "  2. Quit TQSL (Command-Q)."
echo ""
read -r -p "Press Return when both applications are closed..."
echo ""

# Permanent backup destination
DEST="$HOME/Desktop/WSJT-X_config/wsjtx_log_backups"

# WSJT-X source locations
PREFS="$HOME/Library/Preferences"
DATA="$HOME/Library/Application Support"

# Use one timestamp for the folder date and ZIP filename
STAMP=$(date +"%Y-%m-%d_%H-%M-%S")
DATE_DIR="$DEST/${STAMP%%_*}"
ARCHIVE="$DATE_DIR/WSJT-X_backup_$STAMP.zip"

# Step 2: Create the dated folder if it doesn't already exist
mkdir -p "$DATE_DIR"

# Temporary working directory
TEMP=$(mktemp -d)

# Configure Step 10: Automatic cleanup upon script exit
trap 'rm -rf "$TEMP"' EXIT

mkdir -p "$TEMP/WSJT-X_Backup/Preferences"
mkdir -p "$TEMP/WSJT-X_Backup/Application Support"

# Step 3: Copy settings, including named configurations
FOUND=0
for FILE in "$PREFS"/WSJT-X*.ini; do
    if [ -f "$FILE" ]; then
        cp -p "$FILE" "$TEMP/WSJT-X_Backup/Preferences/"
        FOUND=1
    fi
done

# Step 4: Copy QSO logs and application data
for DIR in "$DATA"/WSJT-X*; do
    if [ -d "$DIR" ]; then
        cp -R "$DIR" "$TEMP/WSJT-X_Backup/Application Support/"
        FOUND=1
    fi
done

# Verify that WSJT-X files were found
if [ "$FOUND" -eq 0 ]; then
    echo "ERROR: No WSJT-X files found."
    exit 1
fi

# Step 5: Refresh and back up TQSL configuration
TQSL_BACKUP="$DEST/tqslconfig.tbk"
TQSL_INCLUDED=0

# Do not remove old backup files while TQSL is running.
if pgrep -ix tqsl >/dev/null; then
    echo "ERROR: TQSL is still running. Quit it and rerun the script." >&2
    exit 1
fi

# Delete only matching files in the backup root, not dated ZIPs.
echo "Removing previous TQSL configuration backup files..."
rm -f -- "$DEST"/tqslconfig*.tbk

echo "Launching TQSL to create a fresh configuration backup..."
open -a tqsl
# Cosmetic animation for the existing five-second startup wait.
# This does not measure backup completion; verification follows below.
printf '  ['
printf '%25s' ''
printf ']   0%%'
for ((PROGRESS=1; PROGRESS<=25; PROGRESS++)); do
    sleep 0.2
    printf -v FILLED '%*s' "$PROGRESS" ''
    printf -v EMPTY '%*s' "$((25-PROGRESS))" ''
    printf '\r  [%s%s] %3d%%' "${FILLED// /#}" "$EMPTY" "$((PROGRESS*4))"
done
printf '\n'
osascript -e 'tell application "tqsl" to quit'

# Allow up to 60 seconds for TQSL to finish writing and exit.
for ((WAIT=0; WAIT<60; WAIT++)); do
    if ! pgrep -ix tqsl >/dev/null && [ -s "$TQSL_BACKUP" ]; then
        break
    fi
    sleep 1
done

if pgrep -ix tqsl >/dev/null; then
    echo "ERROR: TQSL did not quit. Check for open dialogs and rerun." >&2
    exit 1
fi

if [ -f "$TQSL_BACKUP" ] && \
   [ ! -L "$TQSL_BACKUP" ] && \
   [ -O "$TQSL_BACKUP" ] && \
   [ -s "$TQSL_BACKUP" ]; then
    chmod 600 "$TQSL_BACKUP"
    mkdir -p "$TEMP/WSJT-X_Backup/TQSL"
    cp -p "$TQSL_BACKUP" "$TEMP/WSJT-X_Backup/TQSL/"
    TQSL_INCLUDED=1
    echo "TQSL backup included."
else
    echo "ERROR: Fresh TQSL backup file missing, empty or unsafe." >&2
    echo "Check TQSL automatic backup preferences and rerun." >&2
    exit 1
fi

# Step 6: Create compressed ZIP archive
ditto -c -k --sequesterRsrc --keepParent \
    "$TEMP/WSJT-X_Backup" "$ARCHIVE"

# Step 7: Restrict archive permissions
chmod 600 "$ARCHIVE"

# Step 8: Verify archive integrity
unzip -tq "$ARCHIVE" >/dev/null

# Require the primary WSJT-X contact log in the verified archive.
if ! unzip -Z -1 "$ARCHIVE" | awk '
    $0 == "WSJT-X_Backup/Application Support/WSJT-X/wsjtx_log.adi" { found = 1 }
    END { exit !found }
'; then
    echo "ERROR: The ZIP does not contain the WSJT-X contact log (wsjtx_log.adi)." >&2
    exit 1
fi

# Step 9: Display backup status, archive location and size
echo ""
echo "Backup successful!"
echo ""
echo "Archive: $ARCHIVE"
echo "Size: $(du -h "$ARCHIVE" | awk '{print $1}')"
echo ""

# Step 11: Verify the archived TQSL backup against the retained source
if [ "$TQSL_INCLUDED" -eq 1 ]; then
    if [ ! -L "$TQSL_BACKUP" ] && \
       [ -O "$TQSL_BACKUP" ] && \
       unzip -p "$ARCHIVE" \
        "WSJT-X_Backup/TQSL/tqslconfig.tbk" \
        | cmp -s - "$TQSL_BACKUP"; then
        echo "TQSL backup verified. Source file retained."
    else
        echo "WARNING: TQSL verification failed."
        echo "TQSL backup source file retained."
    fi
fi

echo ""

# End of script
# Step 10 is automatically executed by the EXIT trap.
