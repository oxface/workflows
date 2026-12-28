line="integration: CI_SHARD_INDEX=${CI_SHARD_INDEX-unset} CI_SHARD_TOTAL=${CI_SHARD_TOTAL-unset}"
echo "$line"
mkdir -p "$CI_REPORTS_DIR"
echo "$line" > "$CI_REPORTS_DIR/shard.txt"
case "$GITHUB_WORKFLOW:${CI_SHARD_INDEX-}" in
  *'shard fails:1') echo 'shard 1 fails on purpose' && exit 1 ;;
  *'shard fails:2') sleep 60 && echo 'shard 2 finished 60 s after it started' ;;
esac
