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
# Version 1.4 | 2026-11-27 | Remove automatic temporary-file cleanup.
# Version 1.5 | 2026-12-02 | Retain the three newest dated TQSL backups.
# Version 1.6 | 2026-12-02 | Preserve dated TQSL backups and archive newest.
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
#    configuration backup (plain or timestamped). The backup includes:
#      - Callsign certificate
#      - Private key
#      - Station locations
#      - Previously signed QSO records
#      - Application preferences
# 6. Creates a uniquely timestamped compressed ZIP archive.
# 7. Restricts archive permissions to protect sensitive data.
# 8. Verifies the integrity of the ZIP archive.
# 9. Displays the backup status, archive location and size.
# 10. Checks the archived TQSL backup and retains the source file.
# 11. Retains only the three newest dated TQSL backup files.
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
# The plain tqslconfig.tbk source is refreshed before TQSL is
# launched. At the end of the script, only the three newest
# tqslconfig-*-*-*-*.tbk files are retained. Dated ZIP archives
# and the plain tqslconfig.tbk source are not deleted.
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

# Temporary working directory (retained after script exit)
TEMP=$(mktemp -d)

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
TQSL_DATED_BACKUP=""
TQSL_INCLUDED=0

# Do not remove old dated backups while TQSL is running.
if pgrep -ix tqsl >/dev/null; then
    echo "ERROR: TQSL is still running. Quit it and rerun the script." >&2
    exit 1
fi

# Remove only the plain backup source. Preserve all timestamped backups.
echo "Removing the previous plain TQSL configuration backup..."
rm -f -- "$TQSL_BACKUP"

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
    if ! pgrep -ix tqsl >/dev/null; then
        # TQSL may create a timestamped file rather than tqslconfig.tbk.
        if compgen -G "$DEST/tqslconfig-*.tbk" >/dev/null; then
            break
        fi
        if [ -s "$TQSL_BACKUP" ]; then
            break
        fi
    fi
    sleep 1
done

if pgrep -ix tqsl >/dev/null; then
    echo "ERROR: TQSL did not quit. Check for open dialogs and rerun." >&2
    exit 1
fi

# Prefer the newest timestamped backup created by TQSL.
for FILE in "$DEST"/tqslconfig-*.tbk; do
    if [ -f "$FILE" ]; then
        if [ -z "$TQSL_DATED_BACKUP" ] || \
           [ "$(stat -f '%m' "$FILE")" -gt "$(stat -f '%m' "$TQSL_DATED_BACKUP")" ]; then
            TQSL_DATED_BACKUP="$FILE"
        fi
    fi
done

# Use the dated backup if present; otherwise use the plain backup source.
if [ -n "$TQSL_DATED_BACKUP" ]; then
    TQSL_SOURCE="$TQSL_DATED_BACKUP"
elif [ -f "$TQSL_BACKUP" ]; then
    TQSL_SOURCE="$TQSL_BACKUP"
else
    TQSL_SOURCE=""
fi

if [ -n "$TQSL_SOURCE" ] && \
   [ ! -L "$TQSL_SOURCE" ] && \
   [ -O "$TQSL_SOURCE" ] && \
   [ -s "$TQSL_SOURCE" ]; then
    chmod 600 "$TQSL_SOURCE"
    mkdir -p "$TEMP/WSJT-X_Backup/TQSL"
    cp -p "$TQSL_SOURCE" "$TEMP/WSJT-X_Backup/TQSL/"
    TQSL_INCLUDED=1
    echo "TQSL backup included: $(basename "$TQSL_SOURCE")"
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

# Step 10: Verify the archived TQSL backup against the retained source
if [ "$TQSL_INCLUDED" -eq 1 ]; then
    TQSL_ARCHIVE_ENTRY="WSJT-X_Backup/TQSL/$(basename "$TQSL_SOURCE")"
    if [ ! -L "$TQSL_SOURCE" ] && \
       [ -O "$TQSL_SOURCE" ] && \
       unzip -p "$ARCHIVE" "$TQSL_ARCHIVE_ENTRY" \
        | cmp -s - "$TQSL_SOURCE"; then
        echo "TQSL backup verified. Source file retained."
    else
        echo "WARNING: TQSL verification failed."
        echo "TQSL backup source file retained."
    fi
fi

echo ""

# Step 11: Retain only the three newest dated TQSL backup files
echo "Retaining the three newest dated TQSL configuration backups..."

BACKUP_LIST=$(mktemp)
for FILE in "$DEST"/tqslconfig-*.tbk; do
    if [ -f "$FILE" ]; then
        printf '%s\t%s\n' "$(stat -f '%m' "$FILE")" "$FILE" >> "$BACKUP_LIST"
    fi
done

if [ -s "$BACKUP_LIST" ]; then
    sort -rn "$BACKUP_LIST" | tail -n +4 | cut -f 2- |
    while IFS= read -r OLD_FILE; do
        if [ -n "$OLD_FILE" ]; then
            echo "Deleting older backup: $OLD_FILE"
            rm -f -- "$OLD_FILE"
        fi
    done

    echo "Remaining dated TQSL backups:"
    for FILE in "$DEST"/tqslconfig-*.tbk; do
        if [ -f "$FILE" ]; then
            echo "  $(basename "$FILE")"
        fi
    done
else
    echo "No dated TQSL configuration backups matched the filename pattern."
fi

rm -f "$BACKUP_LIST"
echo "TQSL backup retention complete."

# End of script
