set -euo pipefail

version=$(sed -n 's/^version = "\(.*\)"$/\1/p' Cargo.toml)
repo="$CI_FORGE_HOST/$(printf '%s' "$CI_REPO" | tr '[:upper:]' '[:lower:]')"
source_commit=$(git log -1 --first-parent --format=%H "$CI_COMMIT_SHA" -- . \
    ':!.woodpecker' ':!.github' ':!tools' ':!docs' ':!compose.yaml' ':!packaging' ':!fiend-android')
test -n "$source_commit"
tag="$repo:$version-$source_commit"
out=target/server
mkdir -p "$out"

inspect_digest() {
    docker buildx imagetools inspect --format '{{.Manifest.Digest}}' "$1"
}

ci_commits=$(git rev-list --first-parent "$source_commit..$CI_COMMIT_SHA")
for commit in "$source_commit" $ci_commits; do
    candidate="$repo:$version-$commit"
    if digest=$(inspect_digest "$candidate" 2>"$out/inspect.err"); then
        echo "Reusing $candidate"
        break
    fi
    error=$(cat "$out/inspect.err")
    case "$error" in
        *"$candidate: not found"*|*"manifest unknown"*) digest= ;;
        *) printf '%s\n' "$error" >&2; exit 1 ;;
    esac
done

if [ -z "$digest" ]; then
    docker buildx build --platform linux/amd64 --tag "$tag" --load .
    docker push "$tag"
    digest=$(inspect_digest "$tag")
fi
printf '%s\n' "$digest" | grep -Eq '^sha256:[0-9a-f]{64}$'
ref="$repo@$digest"
sed -e "s|^  image: .*|  image: $ref|" \
    -e '/^  build: \.$/d' \
    -e 's/^  restart: unless-stopped$/  restart: "no"/' compose.yaml > "$out/compose.yaml"
