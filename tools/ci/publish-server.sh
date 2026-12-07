set -euo pipefail

version=$(sed -n 's/^version = "\(.*\)"$/\1/p' Cargo.toml)
repo="$CI_FORGE_HOST/$(printf '%s' "$CI_REPO" | tr '[:upper:]' '[:lower:]')"
tag="$repo:$version-$CI_COMMIT_SHA"
out=target/server
mkdir -p "$out"

docker buildx build --platform linux/amd64 --tag "$tag" --push .
digest=$(docker buildx imagetools inspect --format '{{.Manifest.Digest}}' "$tag")
printf '%s\n' "$digest" | grep -Eq '^sha256:[0-9a-f]{64}$'
ref="$repo@$digest"
docker buildx imagetools create --prefer-index=false --tag "$repo:latest" "$ref"
sed -e "s|^  image: .*|  image: $ref|" \
    -e '/^  build: \.$/d' \
    -e 's/^  restart: unless-stopped$/  restart: "no"/' compose.yaml > "$out/compose.yaml"
