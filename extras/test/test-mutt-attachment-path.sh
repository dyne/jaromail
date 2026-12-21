#!/usr/bin/env zsh

set -euo pipefail

script_dir="${0:A:h}"
source "${script_dir}/lib/test_helpers.zsh"
test_setup "${0}"

cleanup() {
  test_cleanup
}
trap cleanup EXIT INT TERM

capture_file="${tmp_root}/mutt-env"
export MUTT_ENV_CAPTURE="${capture_file}"

cat > "${test_bin}/mutt" <<'EOF'
#!/usr/bin/env sh
if [ "$1" = "-v" ]; then
  printf '%s\n' 'Mutt 2.2 test build'
  exit 0
fi
printf '%s\n' "${JAROMAILDIR:-}" > "${MUTT_ENV_CAPTURE}"
EOF
chmod +x "${test_bin}/mutt"

cat > "${test_bin}/msedge.exe" <<'EOF'
#!/usr/bin/env sh
printf '%s\n' "$1" > "${EXE_PATH_CAPTURE}"
EOF
chmod +x "${test_bin}/msedge.exe"

cat > "${test_bin}/xdg-open" <<'EOF'
#!/bin/sh
if [ "$1" = -g ]; then shift; fi
[ "$#" -eq 1 ] || exit 1
printf '%s\n' "$1" > "$VIEWER_CAPTURE"
EOF
chmod +x "${test_bin}/xdg-open"
ln -s xdg-open "${test_bin}/open"
ln -s xdg-open "${test_bin}/wslview"
export VIEWER_CAPTURE="${tmp_root}/viewer-path"
export DISPLAY=:123
unset SSH_CONNECTION SSH_TTY WSL_DISTRO_NAME

# Start with the unmodified template and no personal mailcap.
jaro_source open >/dev/null
muttrc_file="${mail_root}/.mutt/rc"
mailcap_file="${mail_root}/.mutt/mailcap"
defaults_file="${mailcap_file}.defaults"
assert_contains "$(cat "${muttrc_file}")" "${mailcap_file}:$HOME/.mailcap:/etc/mailcap:/usr/etc/mailcap:/usr/local/etc/mailcap:${defaults_file}\"" "personal and system viewers precede defaults"
export JARO_ATTACHMENT="${work_root}/mutt/attachment"
export JAROMAILDIR="${mail_root}"
assert_contains "$(cat "${muttrc_file}")" "setenv JARO_ATTACHMENT \"${JARO_ATTACHMENT}\"" "Mutt receives installed attachment helper"
defaults="$(cat "${defaults_file}")"
for mime in 'image/*' 'audio/*' 'video/*' 'application/*' text/calendar text/vcard text/csv; do
  assert_contains "${defaults}" "${mime}; " "default viewer for ${mime}"
done
if grep -Eq '^(text/(plain|html|\*)|\*/\*);' "${defaults_file}"; then
  print -- "ASSERT FAIL (keep Mutt text handling)"
  exit 1
fi

mkdir "${tmp_root}/Mutt cache"
attachment="${tmp_root}/Mutt cache/IMG_5441.jpeg"
print -- 'decoded photo' > "${attachment}"
mailcap_line="$(awk -F';' '$1 == "image/*" { print; exit }' "${defaults_file}")"
mailcap_command="${mailcap_line#*; }"
mailcap_command="${mailcap_command//\%t/image\/jpeg}"
quoted_attachment="'${attachment}'"
sh -c "${mailcap_command//\%s/${quoted_attachment}}"
assert_equal "$(cat "${VIEWER_CAPTURE}")" "${mail_root}/Attachments/IMG_5441.jpeg" "JPEG passed to desktop viewer"
assert_equal "$(cat "${mail_root}/Attachments/IMG_5441.jpeg")" "decoded photo" "viewer gets decoded attachment"

cat > "${mail_root}/Applications.txt" <<'EOF'
# ignored
image/* custom-viewer
application/octet-stream true
EOF
cat > "${mail_root}/mailcap" <<'EOF'
application/pdf; msedge.exe %s
text/plain; less %s
image/jpeg; photo-viewer %s
EOF
mkdir -p "${mail_root}/.mutt"
print -- 'application/*; cp %s /stale/tmp' > "${mail_root}/.mutt/mailcap"
jaro_source open >/dev/null
jaro_source open >/dev/null

assert_equal "$(cat "${capture_file}")" "${mail_root}" "mutt inherits active mail root"

assert_equal "$(grep -Fc 'image/*;' "${defaults_file}")" 2 "one open and one pager entry after repeated launches"
assert_equal "$(awk -F';' '/^image\// {print $1}' "${mailcap_file}")" $'image/jpeg\nimage/*' "user mailcap precedes Applications.txt"
assert_contains "$(cat "${mailcap_file}")" 'custom-viewer "$p"' "wildcard application receives staged path"
if grep -q 'ignored' "${mailcap_file}"; then
  print -- "ASSERT FAIL (skip Applications.txt comments)"
  exit 1
fi
assert_contains "$(cat "${muttrc_file}")" "setenv JAROMAILDIR \"${mail_root}\"" "mutt rc exports active mail root"
assert_contains "$(cat "${muttrc_file}")" "set mailcap_path = \"${mail_root}/.mutt/mailcap:" "mutt uses rebuilt mailcap"
assert_contains "$(cat "${mailcap_file}")" 'p=$(zsh -f "$JARO_ATTACHMENT" stage %s)' "custom viewers use the same persistent storage"
if grep -q '/stale/tmp' "${mailcap_file}"; then
  print -- "ASSERT FAIL (stale mailcap entry removed)"
  exit 1
fi
assert_equal "$(grep -c '^application/pdf;' "${mailcap_file}")" "1" "mailcap rebuilt once per launch"
if [[ -x /usr/bin/wslpath ]]; then
  assert_contains "$(cat "${mailcap_file}")" 'w=$(/usr/bin/wslpath -w "$p") && msedge.exe "$w"' "Windows handler converts staged attachment path"
else
  assert_contains "$(cat "${mailcap_file}")" 'msedge.exe "$p"' "handler receives native staged path"
fi
assert_contains "$(cat "${mailcap_file}")" 'less "$p"' "Unix handler stages attachment"

attachment="${tmp_root}/invoice.pdf"
print -- 'invoice' > "${attachment}"
export EXE_PATH_CAPTURE="${tmp_root}/exe-path"
mailcap_line="$(awk '/^application\/pdf;/ { print; exit }' "${mailcap_file}")"
mailcap_command="${mailcap_line#*; }"
mailcap_command="${mailcap_command//\%s/${attachment}}"
sh -c "${mailcap_command}"
staged_attachment="${mail_root}/Attachments/invoice.pdf"
assert_equal "$(cat "${staged_attachment}")" "invoice" "attachment persists after opening"
expected_attachment="${staged_attachment}"
[[ ! -x /usr/bin/wslpath ]] || expected_attachment="$(/usr/bin/wslpath -w "${staged_attachment}")"
assert_equal "$(cat "${EXE_PATH_CAPTURE}")" "${expected_attachment}" "handler receives staged path"

print -- 'updated invoice' > "${attachment}"
sh -c "${mailcap_command}"
assert_equal "$(cat "${staged_attachment}")" "invoice" "first invoice survives a duplicate name"
assert_equal "$(cat "${mail_root}/Attachments/invoice-1.pdf")" "updated invoice" "second invoice retains its extension"

mailcap_line="$(awk '/^application\/octet-stream;/ { print; exit }' "${mailcap_file}")"
mailcap_command="${mailcap_line#*; }"
mailcap_command="${mailcap_command//\%s/${attachment}}"
ln -s "${staged_attachment}" "${mail_root}/Attachments/invoice-2.pdf"
sh -c "${mailcap_command}"
assert_equal "$(cat "${staged_attachment}")" "invoice" "never overwrite a symlink target"
assert_equal "$(cat "${mail_root}/Attachments/invoice-3.pdf")" "updated invoice" "Applications.txt skips occupied names"

# A terminal session should see a pager entry even with xdg-open on PATH.
unset DISPLAY WAYLAND_DISPLAY
export SSH_CONNECTION=fixture
jaro_source open >/dev/null
assert_equal "$(grep -Fc 'image/*;' "${defaults_file}")" 1 "headless image entry"
assert_contains "$(grep -F 'image/*;' "${defaults_file}")" 'preview %s %t; copiousoutput' "use terminal preview"
assert_contains "$(grep -F 'application/*;' "${defaults_file}")" 'preview %s %t; copiousoutput' "headless document preview"
