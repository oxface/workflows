line="app: CI_SHARD_INDEX=${CI_SHARD_INDEX-unset} CI_SHARD_TOTAL=${CI_SHARD_TOTAL-unset}"
echo "$line"
mkdir -p "$CI_REPORTS_DIR"
echo "$line" > "$CI_REPORTS_DIR/shard.txt"
