set -euo pipefail

tag=$CI_COMMIT_TAG
version=$(sed -n 's/^version = "\(.*\)"[[:space:]]*$/\1/p' Cargo.toml)
[[ $tag == "v$version" && $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || {
    echo "Tag $tag does not match a stable workspace version: $version" >&2
    exit 1
}
url=$CI_FORGE_URL/api/v1/repos/$CI_REPO_OWNER/$CI_REPO_NAME/releases
api() {
    curl -fsS -H "Authorization: token $FORGE_TOKEN" "$@"
}

if [[ $1 == draft ]]; then
    status=$(curl -sS -o /dev/null -w '%{http_code}' -H "Authorization: token $FORGE_TOKEN" "$url/tags/$tag")
    if [[ $status == 404 ]]; then
        data=$(jq -nc --arg tag "$tag" --arg sha "$CI_COMMIT_SHA" \
            '{tag_name:$tag, name:$tag, target_commitish:$sha, draft:true}')
        api -H 'Content-Type: application/json' -d "$data" "$url" >/dev/null
    elif [[ $status != 200 ]]; then
        echo "Release lookup returned HTTP $status" >&2
        exit 1
    fi
fi
release=$(api "$url/tags/$tag")
id=$(jq -er 'select(.draft) | .id' <<< "$release" | tr -d '\r')

upload() {
    local path=$1 name old
    name=$(basename "$path")
    [[ -s $path ]]
    old=$(jq -r --arg name "$name" '.assets[]? | select(.name == $name) | .id' <<< "$release" | tr -d '\r')
    if [[ -n $old ]]; then
        api -X DELETE "$url/$id/assets/$old" >/dev/null
    fi
    api -F "attachment=@$path" "$url/$id/assets" >/dev/null
}

case $1 in
    draft) ;;
    upload)
        shift
        for path in "$@"; do upload "$path"; done
        ;;
    publish)
        tmp=$(mktemp -d)
        trap 'rm -rf "$tmp"' EXIT
        jq -er '.assets | sort_by(.name)[] | select(.name != "SHA256SUMS") |
            [.name, .uuid, .size] | @tsv' <<< "$release" > "$tmp/assets"
        while IFS=$'\t' read -r name uuid size; do
            [[ $name =~ ^[a-zA-Z0-9._+~-]+$ && $uuid =~ ^[0-9a-fA-F-]+$ ]]
            curl -fsSL -u "$FORGE_USER:$FORGE_TOKEN" "$CI_FORGE_URL/attachments/$uuid" -o "$tmp/asset"
            [[ $(wc -c < "$tmp/asset") -eq $size ]]
            digest=$(sha256sum "$tmp/asset")
            printf '%s  %s\n' "${digest%% *}" "$name"
        done < "$tmp/assets" > "$tmp/SHA256SUMS"
        upload "$tmp/SHA256SUMS"
        api -X PATCH -H 'Content-Type: application/json' -d '{"draft":false}' "$url/$id" >/dev/null
        ;;
    *) exit 2 ;;
esac
