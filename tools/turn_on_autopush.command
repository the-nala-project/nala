#!/bin/bash
# Double-click once on each Mac (BJ Dec 27 2026: auto-push). Works wherever the project folder is: it finds it from its own place.
# Turns on .githooks/post-commit (every commit is pushed to GitHub), then pushes anything this Mac has not pushed yet.
cd "$(dirname "$0")/.." || exit 1
echo "Project folder: $(pwd)"
git config core.hooksPath .githooks && echo "Auto-push is ON on this Mac (core.hooksPath = $(git config core.hooksPath))"
b=$(git rev-parse --abbrev-ref HEAD); echo "Branch: $b"
git fetch -q origin && git push -u origin "$b" && echo "Pushed: GitHub has everything committed on $b"
n=$(git status --porcelain | wc -l | tr -d ' ')
[ "$n" = 0 ] || echo "NOTE: $n files here are changed or new and NOT committed, so they are only on this Mac. Tell Claude."
echo; read -n 1 -s -r -p "Press any key to close."
