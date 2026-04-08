#!/usr/bin/env bash
set -euo pipefail

PAL_DIR="${PAL_DIR:-/home/container/Pal}"
MODS_DIR="${PAL_DIR}/Binaries/Win64/ue4ss/Mods"
TMP_DIR="$(mktemp -d)"
[ "${CURSEFORGE_MODS:-0}" = "1" ] || exit 0

# Add or remove CurseForge project URLs here.
MOD_URLS=(
  "https://www.curseforge.com/palworld/lua-code-mods/set-home"
  "https://www.curseforge.com/palworld/lua-code-mods/rewardsengine"
  "https://www.curseforge.com/palworld/lua-code-mods/money-sink-server-side"
  "https://www.curseforge.com/palworld/lua-code-mods/palzones"
)

# CurseForge does not expose a simple anonymous API for these downloads,
# so we keep the current file id + filename mapping here.
declare -A CURSEFORGE_FILES=(
  [set-home]="7527605:SetHome.zip"
  [rewardsengine]="7592005:RewardsEngine.zip"
  [money-sink-server-side]="7503674:MoneySink.zip"
  [palzones]="7675608:PalZones.zip"
)

cleanup() {
  rm -rf "${TMP_DIR}"
}

log() {
  printf '[curseforge] %s\n' "$*"
}

slug_from_url() {
  local url="${1%/}"
  printf '%s\n' "${url##*/}"
}

curseforge_cdn_urls() {
  local file_id="$1"
  local file_name="$2"
  local prefix="${file_id%???}"
  local suffix="${file_id: -3}"

  printf '%s\n' \
    "https://mediafiles.forgecdn.net/files/${prefix}/${suffix}/${file_name}" \
    "https://mediafilez.forgecdn.net/files/${prefix}/${suffix}/${file_name}" \
    "https://edge.forgecdn.net/files/${prefix}/${suffix}/${file_name}"
}

download_zip() {
  local url="$1"
  local output="$2"

  while read -r candidate; do
    if curl -fsSL "${candidate}" -o "${output}"; then
      return
    fi
  done < <(printf '%s\n' "${url}")

  return 1
}

install_mod() {
  local project_url="$1"
  local slug
  local file_meta
  local file_id
  local file_name
  local zip_path

  slug="$(slug_from_url "${project_url}")"
  file_meta="${CURSEFORGE_FILES[${slug}]:-}"

  if [ -z "${file_meta}" ]; then
    log "Unsupported CurseForge project: ${project_url}"
    log "Add '${slug}' to CURSEFORGE_FILES in scripts/curseforge_mods.sh"
    return 1
  fi

  file_id="${file_meta%%:*}"
  file_name="${file_meta#*:}"
  zip_path="${TMP_DIR}/${file_name}"

  log "Downloading ${slug}"
  download_zip "$(curseforge_cdn_urls "${file_id}" "${file_name}")" "${zip_path}"

  log "Installing ${slug}"
  unzip -qo "${zip_path}" -d "${MODS_DIR}"
}

trap cleanup EXIT
mkdir -p "${MODS_DIR}"

for mod_url in "${MOD_URLS[@]}"; do
  install_mod "${mod_url}"
done

log "CurseForge mods installed"
