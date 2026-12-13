#!/bin/sh
# Linux version of build.bat: picture slices, the camo array container and the DLL (cross-compiled with zig).
#   ./build.sh    builds into build/
set -e
cd "$(dirname "$0")"
T=$HOME/geronimo-tools
ZIG="$HOME/.cache/patches-job/zigenv/bin/python -m ziglang"
DOTNET=$T/dotnet/dotnet
export DOTNET_ROOT=$T/dotnet
PARSER=$T/UAssetParser/bin/Debug/net10.0/UAssetParser.dll
RETOC=$(find "$T/retoc_cli-x86_64-unknown-linux-gnu" "$T/retocbin" -type f -name retoc | head -1)
GAME=${GML_GAME_DIR:-$HOME/.var/app/com.valvesoftware.Steam/.local/share/Steam/steamapps/common/GERONIMO}
SDK=${GML_SDK:-$HOME/geronimo-revolver/ref/geronimo-mod-loader/include}

rm -rf build/gen build/stage build/Paks build/legacy build/gamepaks
mkdir -p build/gen build/Paks build/CustomCamo build/gamepaks

# slice order: camo.* first, then by file name as cmd's `dir /on` lists them
list=$(cd Assets && ls | grep -iE '\.(png|jpe?g|webp)$' | LC_ALL=C sort -f)
ordered=$( (echo "$list" | grep -i '^camo\.'; echo "$list" | grep -iv '^camo\.') )
echo '// written by build.sh' > build/gen/camos.rc
: > build/gen/names.txt
n=0
set --
IFS='
'
for f in $ordered; do
  name=${f%.*}
  $DOTNET "$PARSER" camoprep "Assets/$f" "build/gen/$name"
  set -- "$@" "build/gen/$name/slice_2048.png"
  echo "SWATCH$n RCDATA \"build/gen/$name/swatch_512.png\"" >> build/gen/camos.rc
  printf '%s\r\n' "$name" >> build/gen/names.txt
  n=$((n+1))
done
unset IFS
echo 'NAMES RCDATA "build/gen/names.txt"' >> build/gen/camos.rc

# the stock containers only, so an installed ~GML override is never used as the source
for f in "$GAME"/Geronimo/Content/Paks/*; do [ -f "$f" ] && ln -s "$f" build/gamepaks/; done
"$RETOC" to-legacy build/gamepaks build/legacy --version UE5_7 -f "Content/Characters/Common/Camo."
echo "=== camo array + $n slices"
$DOTNET "$PARSER" texarray add build/legacy/Geronimo/Content/Characters/Common/Camo.uasset PF_DXT5 23 build/stage "$@"
# the parser writes Windows separators: turn them into real folders
for f in build/stage/Geronimo/*\\*; do
  to="build/stage/Geronimo/$(basename "$f" | tr '\\' '/')"
  mkdir -p "$(dirname "$to")"
  mv "$f" "$to"
done
"$RETOC" to-zen --version UE5_7 build/stage build/Paks/zzz_CustomCamo_P.utoc

sed 's/build\\\\gen\\\\camos.rc/build\/gen\/camos.rc/' src/CustomCamo.rc > build/gen/CustomCamo.rc
$ZIG rc /i src /i . /fo build/gen/CustomCamo.res build/gen/CustomCamo.rc
$ZIG c++ -target x86_64-windows-gnu -std=c++20 -O2 -shared -s -DUNICODE -D_UNICODE -I "$SDK" \
  src/CustomCamo.cpp build/gen/CustomCamo.res -o build/CustomCamo/CustomCamo.dll
rm -f build/CustomCamo/*.lib
echo "=== done"
