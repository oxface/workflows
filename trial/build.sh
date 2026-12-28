echo "build in $GITHUB_WORKFLOW"
case "$GITHUB_WORKFLOW" in *'build fails'*) exit 1 ;; esac
