# Framed Omarchy panels are generated from the stock panels, so they are
# compared/regenerated rather than copied; also owns the shell restart that
# the regeneration requires. The notifications clone is synced here (with the
# Loom recording card vendored directly in the repo) so changes trigger a full
# shell restart rather than a bar-only plugin rescan.

if [[ "$OS_NAME" == "Linux" ]]; then
    # Keep upstream translations/metadata, replacing only the browser command.
    zen_desktop_source="${CONFIG_ZEN_DESKTOP_SOURCE:-/usr/share/applications/zen.desktop}"
    if [[ -f "$zen_desktop_source" ]]; then
        zen_desktop_expected=$(mktemp)
        python3 - "$zen_desktop_source" "$zen_desktop_expected" "$HOME/.local/bin/zen" <<'PY'
from pathlib import Path
import re, sys
source, dest, binary = sys.argv[1:]
quoted = '"' + re.sub(r'([\\"`$])', r'\\\1', binary) + '"'
text = re.sub(r'^Exec=.*$', lambda _: 'Exec=' + quoted + ' %u', Path(source).read_text(), count=1, flags=re.M)
Path(dest).write_text(text)
PY
        copy_required "$zen_desktop_expected" "$HOME/.local/share/applications/zen.desktop"
        rm -f "$zen_desktop_expected"
    fi
    if (( CHECK )); then
        zen_lib="$HOME/.local/lib/ffmpeg-firefox/libavcodec.so.62"
        [[ -f "$zen_lib" ]] || report_drift "$zen_lib" "" "missing Zen media compatibility libraries; run software installer"
    fi

    framed_panels_changed=""
    notifications_changed=""
    notifications_src="$SCRIPT_DIR/system/omarchy/plugins/andres.notifications"
    notifications_live="$HOME/.config/omarchy/plugins/andres.notifications"
    if (( CHECK )); then
        # Generate into a scratch root and diff against the live plugins.
        framed_panels_tmp="$(mktemp -d)"
        if OMARCHY_CONFIG_ROOT="$framed_panels_tmp" python "$SCRIPT_DIR/system/omarchy/install-framed-panels.py" >/dev/null 2>&1; then
            for generated in "$framed_panels_tmp"/plugins/andres.*; do
                live="$HOME/.config/omarchy/plugins/$(basename "$generated")"
                if [[ ! -d "$live" ]] || ! diff -qr "$generated" "$live" >/dev/null 2>&1; then
                    report_drift "$live" "$generated"
                fi
            done
        else
            report_drift "framed panels" "" "generation FAILED (upstream panel source changed)"
        fi
        rm -rf "$framed_panels_tmp"

        if [[ ! -d $notifications_live ]] || ! diff -qr "$notifications_src" "$notifications_live" >/dev/null 2>&1; then
            report_drift "$notifications_live" "$notifications_src"
        fi
    else
        if ! framed_panels_changed=$(python "$SCRIPT_DIR/system/omarchy/install-framed-panels.py"); then
            report_warning 'Framed panel generation FAILED (upstream panel source changed).'
            if command -v notify-send >/dev/null 2>&1; then
                notify-send -u critical "Config replay" "Framed panels failed to regenerate" || true
            fi
            framed_panels_changed=""
        fi

        if [[ ! -d $notifications_live ]] || ! diff -qr "$notifications_src" "$notifications_live" >/dev/null 2>&1; then
            copy_dir_required "$notifications_src" "$notifications_live"
            notifications_changed=1
        fi
    fi
    if (( ! CHECK )); then
        if [[ -n "$framed_panels_changed" || -n "$notifications_changed" ]]; then
            printf 'Updated framed Omarchy panels\n'
            omarchy restart shell || true
        else
            omarchy-shell shell rescanPlugins >/dev/null 2>&1 || true
        fi
    fi
fi
