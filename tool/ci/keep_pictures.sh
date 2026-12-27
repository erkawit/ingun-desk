#!/bin/bash
# Puts shots/ where people can look at it: refs/pictures/<branch>/<job>.
[ -n "$(ls shots 2>/dev/null)" ] || exit 0
cd shots && git init -q -b pictures && git add .
git -c user.name=ci -c user.email=ci@users.noreply.github.com commit -qm "Pictures of $GITHUB_SHA"
git push -qf "https://x-access-token:$TOKEN@github.com/$GITHUB_REPOSITORY" "HEAD:refs/pictures/$BRANCH/$JOB" || echo "::warning::Another build was saving its pictures."
