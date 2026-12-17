#!/bin/sh
# Copyright (c) Meta Platforms, Inc. and affiliates.
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#     http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.

# Regenerates components/muse/fonts/muse_font_misans_16.c: MiSans Medium at
# 16 px, 4 bpp, for CJK punctuation, the 6763 hanzi of GB2312, the fullwidth
# forms and every CJK codepoint used by muse_lang.c. Needs curl, unzip,
# shasum, python3 and npx. Set MISANS_ZIP to reuse an already downloaded
# official MiSans.zip instead of fetching it again.
set -eu

HERE="$(cd "$(dirname "$0")/../.." && pwd)"
OUT="$HERE/components/muse/fonts/muse_font_misans_16.c"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# MiSans Global, official Xiaomi download (hyperos.mi.com/font/zh/download/).
ZIP_SHA256=b6aa1fc827035922612df8edf36e5609bca1c5441e25cd57572204569b7b81d9
OTF_SHA256=f9239c75fa0a661b788916250c6d4ad0d52d8a643f1ce2a9142f6588d4d2cb64
ZIP_URL=https://hyperos.mi.com/font-download/MiSans.zip

if [ -n "${MISANS_ZIP:-}" ]; then
    ZIP="$MISANS_ZIP"
else
    ZIP="$TMP/MiSans.zip"
    curl -fsSL -o "$ZIP" "$ZIP_URL"
fi
echo "$ZIP_SHA256  $ZIP" | shasum -a 256 -c - >/dev/null || {
    echo "MiSans.zip: SHA-256 is not $ZIP_SHA256; not writing $OUT" >&2
    exit 1
}
unzip -p "$ZIP" "MiSans/otf/MiSans-Medium.otf" > "$TMP/misans.otf"
echo "$OTF_SHA256  $TMP/misans.otf" | shasum -a 256 -c - >/dev/null || {
    echo "MiSans-Medium.otf: SHA-256 is not $OTF_SHA256; not writing $OUT" >&2
    exit 1
}

# GB2312's hanzi plus every CJK/fullwidth character that appears in the UI
# language table, so no translated label can fall back to a missing glyph.
HANZI=$(python3 - "$HERE/components/muse/muse_lang.c" <<'PY'
import sys
cps = set()
for hi in range(0xB0, 0xF8):
    for lo in range(0xA1, 0xFF):
        try:
            cps.add(ord(bytes([hi, lo]).decode("gb2312")))
        except UnicodeDecodeError:
            pass
with open(sys.argv[1], encoding="utf-8") as f:
    for ch in f.read():
        cp = ord(ch)
        if 0x3000 <= cp <= 0x30FF or 0xFF00 <= cp <= 0xFFEF or 0x3400 <= cp <= 0x9FFF:
            cps.add(cp)
print(",".join(hex(c) for c in sorted(cps)))
PY
)
npx -y lv_font_conv@1.5.3 --font "$TMP/misans.otf" --size 16 --bpp 4 \
    --format lvgl --lv-font-name muse_font_misans_16 --no-compress \
    -r 0x3000-0x30FF -r 0xFF00-0xFFEF -r "$HANZI" -o "$TMP/font.c"
# Xiaomi's notice, above lv_font_conv's own header.
{ cat <<'EOF'
/*
 * MiSans Medium from MiSans Global (https://hyperos.mi.com/font/zh/), an
 * unaltered subset converted for LVGL by tools/muse/gen_cjk_misans_font.sh.
 * Copyright © 2020-2025 Beijing Xiaomi Mobile Software Co.,Ltd.
 * All Rights Reserved.
 * Licensed under the MiSans Font Intellectual Property License Agreement;
 * see LICENSE-misans.txt.
 */

EOF
  sed -e 's|#include "lvgl/lvgl.h"|#include "lvgl.h"|' -e "s|$TMP/||g" "$TMP/font.c"; } > "$OUT"
echo "wrote $OUT"
