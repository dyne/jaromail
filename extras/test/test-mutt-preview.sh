#!/usr/bin/env zsh
source "${0:A:h}/lib/module_helpers.zsh"

export JAROMAILDIR="$tmp_root/mail root"
helper="$repo_root/src/mutt/attachment"
bins="$tmp_root/viewers"
mkdir "$bins"
for tool in cat mkdir rm; do
  ln -s "${commands[$tool]}" "$bins/$tool"
done
zsh_bin=${commands[zsh]}

# Isolate detection and viewers from whatever the host has installed.
cat > "$bins/file" <<'EOF'
#!/bin/sh
[ "$1" = -b ] && [ "$2" = --mime-type ] || exit 1
printf '%s\n' "$DETECT"
EOF
cat > "$bins/viewer" <<'EOF'
#!/bin/sh
printf '%s' "${0##*/}"
printf ' <%s>' "$@"
printf '\n'
exit "${VIEWER_STATUS:-0}"
EOF
chmod +x "$bins/file" "$bins/viewer"
for tool in chafa pdftotext unzip tar antiword pandoc xls2csv xlsx2csv xdg-open; do
  ln -s viewer "$bins/$tool"
done
attachment() {
  PATH="$bins" "$zsh_bin" -f "$helper" "$@"
}

export DETECT=image/jpeg
photo="$tmp_root/family photo.bin"
print -r -- 'photo' > "$photo"
assert_contains "$(attachment preview "$photo" application/octet-stream)" 'chafa <--format=symbols>' 'sniffed generic JPEG'
assert_equal "$(attachment open "$photo" application/octet-stream xdg-open)" "xdg-open <$JAROMAILDIR/Attachments/family photo.bin-1.jpg>" 'desktop gets a JPEG suffix'
export DETECT=application/pdf
assert_contains "$(attachment preview "$photo" application/octet-stream)" 'pdftotext <' 'sniffed generic PDF'
export DETECT=application/zip
assert_contains "$(attachment preview "$photo" application/octet-stream)" 'unzip <-l>' 'list ZIP without unpacking'
print -r -- 'container' > "$tmp_root/letter.docx"
assert_contains "$(attachment preview "$tmp_root/letter.docx" application/octet-stream)" 'pandoc <--sandbox> <-f> <docx>' 'DOCX in ZIP container'
print -r -- 'container' > "$tmp_root/table.xlsx"
assert_contains "$(attachment preview "$tmp_root/table.xlsx" application/octet-stream)" 'xlsx2csv <' 'XLSX in ZIP container'
export DETECT=''
assert_contains "$(attachment preview "$photo" application/msword)" 'antiword <' 'legacy Word'
assert_contains "$(attachment preview "$photo" application/vnd.oasis.opendocument.text)" 'pandoc <--sandbox> <-f> <odt>' 'OpenDocument'
assert_contains "$(attachment preview "$photo" application/x-tar)" 'tar <-tf>' 'list tar without unpacking'

rm "$bins/chafa"
diagnostic="$(attachment preview "$photo" image/jpeg)"
assert_contains "$diagnostic" 'Install chafa' 'missing viewer suggestion'
assert_contains "$diagnostic" "$JAROMAILDIR/Attachments/" 'show saved location'
diagnostic="$(VIEWER_STATUS=1 attachment preview "$photo" application/pdf)"
assert_contains "$diagnostic" 'could not preview' 'failed converter'
assert_contains "$diagnostic" "$JAROMAILDIR/Attachments/" 'failed conversion preserves file'

blocked() {
  local result rc=0
  result="$(attachment open "$1" "$2" xdg-open 2>&1)" || rc=$?
  assert_equal "$rc" 1 "blocked $1"
  assert_contains "$result" 'Refusing to launch' "refusal for $1"
  assert_contains "$result" "$JAROMAILDIR/Attachments/" 'blocked file location'
  [[ $result != *xdg-open* ]] || return 1
}
export DETECT=application/x-executable
blocked "$photo" image/jpeg
rm "$bins/file"
blocked "$photo" application/x-shellscript
for ext in EXE desktop lnk cmd py; do
  print -r -- 'fixture' > "$tmp_root/test.$ext"
  blocked "$tmp_root/test.$ext" image/jpeg
done
for header in '#!/bin/sh' '[Desktop Entry]' $'\x7fELF'; do
  print -r -- "$header" > "$photo"
  blocked "$photo" image/jpeg
done
