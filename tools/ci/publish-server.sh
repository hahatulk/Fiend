set -euo pipefail

version=$(sed -n 's/^version = "\(.*\)"$/\1/p' Cargo.toml)
repo="$CI_FORGE_HOST/$(printf '%s' "$CI_REPO" | tr '[:upper:]' '[:lower:]')"
tag="$repo:$version-$CI_COMMIT_SHA"
out=target/server
mkdir -p "$out"

inspect_digest() {
    docker buildx imagetools inspect --format '{{.Manifest.Digest}}' "$tag"
}

if digest=$(inspect_digest 2>"$out/inspect.err"); then
    echo "Reusing $tag"
else
    error=$(cat "$out/inspect.err")
    case "$error" in
        *"$tag: not found"*|*"manifest unknown"*) ;;
        *) printf '%s\n' "$error" >&2; exit 1 ;;
    esac
    docker buildx build --platform linux/amd64 --tag "$tag" --load .
    docker push "$tag"
    digest=$(inspect_digest)
fi
printf '%s\n' "$digest" | grep -Eq '^sha256:[0-9a-f]{64}$'
ref="$repo@$digest"
sed -e "s|^  image: .*|  image: $ref|" \
    -e '/^  build: \.$/d' \
    -e 's/^  restart: unless-stopped$/  restart: "no"/' compose.yaml > "$out/compose.yaml"
