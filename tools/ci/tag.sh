set -euo pipefail

auth=$(printf '%s:%s' "$FORGE_USER" "$FORGE_TOKEN" | base64 | tr -d '\n')
git -c "http.extraHeader=Authorization: Basic $auth" fetch --tags "$CI_REPO_CLONE_URL"
version=$(sed -n 's/^version = "\([0-9.]*\)"$/\1/p' Cargo.toml)
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
latest=$(git tag --list 'v*' --sort=-v:refname | awk '/^v[0-9]+\.[0-9]+\.[0-9]+$/ && !seen++')
if [[ -n $latest ]]; then
    for tag in $(git tag --list 'v*' --contains "$CI_COMMIT_SHA"); do
        if [[ $(git show -s --format=%P "$tag^{commit}") == "$CI_COMMIT_SHA" &&
              $(git show -s --format=%s "$tag^{commit}") == "Release $tag" ]]; then
            echo "$tag already builds $CI_COMMIT_SHA"
            exit 0
        fi
    done
    version=$(printf '%s\n' "$version" "${latest#v}" | sort -V | tail -1)
fi
next=${version%.*}.$(( ${version##*.} + 1 ))
tag=v$next

sed "s/^version = \"[0-9.]*\"$/version = \"$next\"/" Cargo.toml > Cargo.toml.next
mv Cargo.toml.next Cargo.toml
cargo update --workspace
(cd fiend-panel/web && npm version "$next" --no-git-tag-version --ignore-scripts)
git add Cargo.toml Cargo.lock fiend-panel/web/package{,-lock}.json
git -c user.name=Woodpecker -c user.email=ci@localhost.invalid commit -m "Release $tag"
git -c "http.extraHeader=Authorization: Basic $auth" push "$CI_REPO_CLONE_URL" "HEAD:refs/tags/$tag"
