#!/usr/bin/env bash
set -euo pipefail

[ "${INSTALL_MODS:-0}" = "1" ] || exit 0

PAL_DIR="${PAL_DIR:-/home/container/Pal}"
WIN64_DIR="${PAL_DIR}/Binaries/Win64"
MODS_DIR="${WIN64_DIR}/ue4ss/Mods"
TMP_DIR="$(mktemp -d)"
UE4SS_URL="${UE4SS_URL:-}"

cleanup() {
  rm -rf "${TMP_DIR}"
}

log() {
  printf '[mods] %s\n' "$*"
}

asset_url() {
  local repo="$1"
  local release="${2:-latest}"
  local pattern="$3"

  curl -fsSL "https://api.github.com/repos/${repo}/releases/${release}" \
    | python3 -c 'import json,re,sys
release = json.load(sys.stdin)
pattern = re.compile(sys.argv[1], re.I)
for asset in release.get("assets", []):
    url = asset.get("browser_download_url", "")
    if pattern.search(asset.get("name", "")) or pattern.search(url):
        print(url)
        raise SystemExit(0)
raise SystemExit(1)' "${pattern}"
}

download() {
  local repo="$1"
  local release="$2"
  local pattern="$3"
  local output="$4"

  curl -fsSL "$(asset_url "${repo}" "${release}" "${pattern}")" -o "${output}"
}

download_ue4ss() {
  local output="$1"

  if [ -n "${UE4SS_URL}" ]; then
    curl -fsSL "${UE4SS_URL}" -o "${output}"
    return
  fi

  download UE4SS-RE/RE-UE4SS tags/experimental-latest '^UE4SS_.*\.zip$' "${output}"
}

install_paldefender() {
  unzip -qo "${TMP_DIR}/paldefender.zip" -d "${TMP_DIR}/paldefender"

  if [ -f "${TMP_DIR}/paldefender/PalDefender.dll" ]; then
    cp -f "${TMP_DIR}/paldefender/"*.dll "${WIN64_DIR}/"
    return
  fi

  find "${TMP_DIR}/paldefender" -type d -name PalDefender -exec cp -a {} "${MODS_DIR}/" \; -quit
}



trap cleanup EXIT
mkdir -p "${WIN64_DIR}" "${MODS_DIR}"

log "Installing mods"
download Ultimeit/PalDefender latest '^PalDefender\.zip$' "${TMP_DIR}/paldefender.zip"
install_paldefender

download_ue4ss "${TMP_DIR}/ue4ss.zip"
unzip -qo "${TMP_DIR}/ue4ss.zip" -d "${WIN64_DIR}"

download Okaetsu/PalSchema latest '\.zip$' "${TMP_DIR}/palschema.zip"
unzip -qo "${TMP_DIR}/palschema.zip" -d "${TMP_DIR}/palschema"
find "${TMP_DIR}/palschema" -type d -name PalSchema -exec cp -a {} "${MODS_DIR}/" \; -quit


log "Mods installed"
