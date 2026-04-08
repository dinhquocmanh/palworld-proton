#!/usr/bin/env bash
set -euo pipefail

APP_ID="${APP_ID:-2394010}"
BASE_DIR="${BASE_DIR:-/home/container}"
STEAMCMD_DIR="${STEAMCMD_DIR:-/tmp/steamcmd}"
STEAM_USER="${STEAM_USER:-anonymous}"
STEAM_PASS="${STEAM_PASS:-}"
STEAM_AUTH="${STEAM_AUTH:-}"
PORT="${PORT:-8211}"
PLAYERS="${PLAYERS:-32}"
VALIDATE="${VALIDATE:-0}"
AUTO_UPDATE="${AUTO_UPDATE:-1}"
PUBLIC_LOBBY="${PUBLIC_LOBBY:-1}"
SERVER_ARGS="${SERVER_ARGS:-}"

SERVER_EXE="${BASE_DIR}/Pal/Binaries/Win64/PalServer-Win64-Shipping-Cmd.exe"
CONFIG_DIR="${BASE_DIR}/Pal/Saved/Config/WindowsServer"
DEFAULT_CONFIG="${BASE_DIR}/DefaultPalWorldSettings.ini"
SERVER_SETTINGS_DIR="${BASE_DIR}/server_settings"

log() {
  printf '[palworld] %s\n' "$*"
}

bootstrap_steamcmd() {
  if [ -x "${STEAMCMD_DIR}/steamcmd.sh" ]; then
    return
  fi

  local tmp_dir
  tmp_dir="$(mktemp -d)"

  log "Downloading SteamCMD"
  mkdir -p "${STEAMCMD_DIR}"
  curl -fsSL \
    https://steamcdn-a.akamaihd.net/client/installer/steamcmd_linux.tar.gz \
    -o "${tmp_dir}/steamcmd.tar.gz"
  tar -xzf "${tmp_dir}/steamcmd.tar.gz" -C "${STEAMCMD_DIR}"
  rm -rf "${tmp_dir}"
}

install_server() {
  if [ "${AUTO_UPDATE}" != "1" ] && [ -f "${SERVER_EXE}" ]; then
    log "Skipping update"
    return
  fi

  bootstrap_steamcmd

  log "Installing or updating Palworld dedicated server"
  mkdir -p \
    "${BASE_DIR}/.steam/sdk32" \
    "${BASE_DIR}/.steam/sdk64" \
    "${CONFIG_DIR}"

  local cmd=(
    "${STEAMCMD_DIR}/steamcmd.sh"
    +force_install_dir "${BASE_DIR}"
    +login "${STEAM_USER}"
  )

  if [ -n "${STEAM_PASS}" ]; then
    cmd+=("${STEAM_PASS}")
  fi

  if [ -n "${STEAM_AUTH}" ]; then
    cmd+=("${STEAM_AUTH}")
  fi

  cmd+=(
    +@sSteamCmdForcePlatformType windows
    +app_update "${APP_ID}"
  )

  if [ "${VALIDATE}" = "1" ]; then
    cmd+=(validate)
  fi

  cmd+=(+quit)
  "${cmd[@]}"

  cp -f "${STEAMCMD_DIR}/linux32/steamclient.so" "${BASE_DIR}/.steam/sdk32/steamclient.so"
  cp -f "${STEAMCMD_DIR}/linux64/steamclient.so" "${BASE_DIR}/.steam/sdk64/steamclient.so"
}

seed_config() {
  mkdir -p "${CONFIG_DIR}"

  if [ ! -f "${CONFIG_DIR}/PalWorldSettings.ini" ] && [ -f "${DEFAULT_CONFIG}" ]; then
    log "Creating default PalWorldSettings.ini"
    cp "${DEFAULT_CONFIG}" "${CONFIG_DIR}/PalWorldSettings.ini"
  fi
}

link_managed_config() {
  local source_path="$1"
  local target_path="$2"

  mkdir -p "$(dirname "${source_path}")" "$(dirname "${target_path}")"

  if [ ! -e "${source_path}" ] && [ -f "${target_path}" ] && [ ! -L "${target_path}" ]; then
    cp -f "${target_path}" "${source_path}"
  fi

  if [ ! -e "${source_path}" ]; then
    log "Skipping missing managed config: ${source_path}"
    return
  fi

  rm -f "${target_path}"
  ln -s "${source_path}" "${target_path}"
}

link_server_settings() {
  link_managed_config \
    "${SERVER_SETTINGS_DIR}/money_sink/Config.lua" \
    "${BASE_DIR}/Pal/Binaries/Win64/ue4ss/Mods/MoneySink/Scripts/Config/Config.lua"

  link_managed_config \
    "${SERVER_SETTINGS_DIR}/palzones/zones.json" \
    "${BASE_DIR}/Pal/Binaries/Win64/ue4ss/Mods/PalZones/config/zones.json"

  link_managed_config \
    "${SERVER_SETTINGS_DIR}/rewardsengine/config.lua" \
    "${BASE_DIR}/Pal/Binaries/Win64/ue4ss/Mods/RewardsEngine/Scripts/config.lua"

  link_managed_config \
    "${SERVER_SETTINGS_DIR}/paldefender/Config.json" \
    "${BASE_DIR}/Pal/Binaries/Win64/PalDefender/Config.json"

  link_managed_config \
    "${SERVER_SETTINGS_DIR}/palworld/PalWorldSettings.ini" \
    "${BASE_DIR}/Pal/Saved/Config/WindowsServer/PalWorldSettings.ini"
}

prepare_proton() {
  export HOME="${BASE_DIR}"
  export STEAMAPPID="${APP_ID}"
  export SteamAppId="${APP_ID}"
  export STEAM_COMPAT_CLIENT_INSTALL_PATH="${BASE_DIR}/.steam/steam"
  export STEAM_COMPAT_DATA_PATH="${STEAM_COMPAT_CLIENT_INSTALL_PATH}/steamapps/compatdata/${APP_ID}"
  export STEAM_COMPAT_INSTALL_PATH="${BASE_DIR}"
  export WINEPREFIX="${STEAM_COMPAT_DATA_PATH}/pfx"

  mkdir -p \
    "${STEAM_COMPAT_CLIENT_INSTALL_PATH}/steamapps" \
    "${STEAM_COMPAT_DATA_PATH}"

  local dll_overrides="dwmapi=n,b"

  if [ -f "${BASE_DIR}/Pal/Binaries/Win64/d3d9.dll" ]; then
    dll_overrides="${dll_overrides};d3d9=n,b"
  fi

  if [ -n "${WINEDLLOVERRIDES:-}" ]; then
    export WINEDLLOVERRIDES="${dll_overrides};${WINEDLLOVERRIDES}"
  else
    export WINEDLLOVERRIDES="${dll_overrides}"
  fi

  log "WINEDLLOVERRIDES=${WINEDLLOVERRIDES}"
}

start_server() {
  if [ ! -f "${SERVER_EXE}" ]; then
    log "Palworld server binary not found: ${SERVER_EXE}"
    exit 1
  fi

  local args=(
    "${SERVER_EXE}"
    -port="${PORT}"
    -players="${PLAYERS}"
    -log
    -useperfthreads
    -NoAsyncLoadingThread
    -UseMultithreadForDS
  )

  if [ "${PUBLIC_LOBBY}" = "1" ]; then
    args+=(-publiclobby)
  fi

  if [ -n "${SERVER_ARGS}" ]; then
    local extra_args=()
    read -r -a extra_args <<< "${SERVER_ARGS}"
    args+=("${extra_args[@]}")
  fi

  log "Starting Palworld server"
  exec proton run "${args[@]}"
}

main() {
  install_server
  seed_config
  /opt/palworld/install_mods.sh
  /opt/palworld/curseforge_mods.sh
  link_server_settings
  prepare_proton
  start_server
}

main "$@"
