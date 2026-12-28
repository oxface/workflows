set -euo pipefail
[[ "$GITHUB_WORKFLOW" == *"no output"* ]] && { echo "build writes nothing"; exit 0; }
one="src/One/bin/Debug/net11.0" two="src/Two words/bin/Debug/net11.0" three="src/Three/obj/Debug"
mkdir -p "$one/.hidden" "$two" "$three" .artifacts
head -c 50000000 /dev/urandom > "$one/payload.dll"
cp "$one/payload.dll" "$two/payload.dll"
cp "$one/payload.dll" "$three/payload.dll"
printf '#!/bin/sh\necho ran\n' > "$two/tool" && chmod 755 "$two/tool"
echo private > "$two/private.txt" && chmod 600 "$two/private.txt"
ln -s payload.dll "$two/link.dll"
echo hidden > "$one/.hidden/.file"
echo "$GITHUB_RUN_ATTEMPT" > .artifacts/build-attempt
bash trial/list.sh | tee .artifacts/manifest
