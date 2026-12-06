set -euo pipefail

version=${CI_COMMIT_TAG#v}
image=$CI_FORGE_HOST/$(printf '%s' "$CI_REPO" | tr '[:upper:]' '[:lower:]')
export DOCKER_CONFIG
DOCKER_CONFIG=$(mktemp -d)
builder=fiend-$CI_REPO_ID-$CI_PIPELINE_NUMBER
trap 'docker buildx rm "$builder" >/dev/null 2>&1 || true; rm -rf "$DOCKER_CONFIG"' EXIT
printf '%s' "$FORGE_TOKEN" | docker login "$CI_FORGE_HOST" -u "$FORGE_USER" --password-stdin
docker buildx create --name "$builder" --driver docker-container
docker buildx build --builder "$builder" --platform linux/amd64,linux/arm64 \
    --tag "$image:$version" --tag "$image:${version%.*}" \
    --label "org.opencontainers.image.revision=$CI_COMMIT_SHA" \
    --label "org.opencontainers.image.source=$CI_REPO_URL" --push .
