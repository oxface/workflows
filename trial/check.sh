set -euo pipefail
echo "$1: shard ${CI_SHARD_INDEX:-none} of ${CI_SHARD_TOTAL:-none}, attempt $GITHUB_RUN_ATTEMPT"
if [[ "$GITHUB_WORKFLOW" == *"no output"* ]]; then
  others=$(git ls-files --others --ignored --exclude-standard | { grep -v '^node_modules/' || true; })
  [[ -z "$others" ]] || { echo "unexpected: $others"; exit 1; }
  echo "no outputs restored, as expected"
  exit 0
fi
[[ $(wc -l < .artifacts/manifest) == 13 ]] || { echo "the manifest is incomplete"; exit 1; }
bash trial/list.sh | diff .artifacts/manifest -
[[ $("src/Two words/bin/Debug/net11.0/tool") == ran ]]
cmp "src/Two words/bin/Debug/net11.0/link.dll" src/One/bin/Debug/net11.0/payload.dll
echo "outputs of build attempt $(cat .artifacts/build-attempt) are identical: checksums, modes, times, link"
if [[ "$GITHUB_WORKFLOW" == *rerun* && "$1" == integration && "$GITHUB_RUN_ATTEMPT" == 1 ]]; then
  echo "fails on the first attempt on purpose"
  exit 1
fi
