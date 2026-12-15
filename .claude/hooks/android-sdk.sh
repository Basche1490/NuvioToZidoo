#!/bin/bash
# Clabile: Android SDK for Claude Code cloud sessions.
#
# The same file does two jobs:
#
#  1. Cloud environment setup script. Paste it into the Code tab's environment
#     dialog (Setup script). It installs the Android SDK once, and the
#     environment cache keeps it for later sessions.
#
#  2. SessionStart hook in an Android repo (.claude/hooks/android-sdk.sh).
#     In cloud sessions only, it checks the SDK is there (installing it if the
#     environment has no setup script), points Gradle at it through
#     local.properties, and tells Claude how to build. On your own computer it
#     does nothing.
#
# The environment needs dl.google.com in its Allowed domains: the default
# allowlist has maven.google.com and gradle.org, but the SDK and AndroidX
# downloads come from dl.google.com.
#
# It always exits 0, so a network hiccup never stops a session from starting.

SDK="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-/opt/android-sdk}}"
PACKAGES=(
  "platform-tools"
  "platforms;android-36"
  "platforms;android-35"
  "build-tools;36.0.0"
  "build-tools;35.0.0"
)
REPO_URL="https://dl.google.com/android/repository"
# Used only when the current version can't be read from Google's package list.
FALLBACK_TOOLS_ZIP="commandlinetools-linux-13114758_latest.zip"

log() { echo "[android-sdk] $*" >&2; }

# A hook has CLAUDE_PROJECT_DIR; the setup script runs before Claude Code starts
# and doesn't.
hook_mode=false
[ -n "${CLAUDE_PROJECT_DIR:-}" ] && hook_mode=true

# Hooks also run on your own computer, where Android Studio owns the SDK.
if $hook_mode && [ "${CLAUDE_CODE_REMOTE:-}" != "true" ]; then
  exit 0
fi

# sdkmanager is Java and ignores HTTPS_PROXY. Pass the proxy on unless the JVM
# already has one configured.
proxy_args=()
proxy="${HTTPS_PROXY:-${https_proxy:-}}"
if [ -n "$proxy" ] && [[ "${JAVA_TOOL_OPTIONS:-}" != *proxyHost* ]]; then
  hostport="${proxy#*://}"
  hostport="${hostport#*@}"
  hostport="${hostport%%/*}"
  if [[ "$hostport" == *:* ]]; then
    proxy_args=(--proxy=http "--proxy_host=${hostport%:*}" "--proxy_port=${hostport##*:}")
  fi
fi

sdkmanager_bin="$SDK/cmdline-tools/latest/bin/sdkmanager"

# A quick look, so a session whose environment blocks Google doesn't wait on
# downloads that can't work.
can_reach_google() {
  curl -fsS -o /dev/null --connect-timeout 5 --max-time 15 "$REPO_URL/repository2-3.xml" 2>/dev/null
}

install_cmdline_tools() {
  [ -x "$sdkmanager_bin" ] && return 0
  local zip tmp
  zip="$(curl -fsSL --retry 3 --connect-timeout 10 --max-time 60 "$REPO_URL/repository2-3.xml" 2>/dev/null \
    | grep -oE 'commandlinetools-linux-[0-9]+_latest\.zip' | sort -u -t- -k3,3n | tail -1)"
  [ -n "$zip" ] || zip="$FALLBACK_TOOLS_ZIP"
  tmp="$(mktemp -d)"
  log "Downloading Android command-line tools ($zip)"
  if ! curl -fsSL --retry 3 --connect-timeout 10 --max-time 300 -o "$tmp/tools.zip" "$REPO_URL/$zip"; then
    log "Can't reach dl.google.com. Add it to this cloud environment's Allowed domains."
    rm -rf "$tmp"
    return 1
  fi
  if command -v unzip >/dev/null 2>&1; then
    unzip -q "$tmp/tools.zip" -d "$tmp"
  else
    python3 -m zipfile -e "$tmp/tools.zip" "$tmp"
    chmod -R u+x "$tmp/cmdline-tools/bin"
  fi
  mkdir -p "$SDK/cmdline-tools"
  rm -rf "$SDK/cmdline-tools/latest"
  mv "$tmp/cmdline-tools" "$SDK/cmdline-tools/latest"
  rm -rf "$tmp"
}

accept_licenses() {
  if yes 2>/dev/null | "$sdkmanager_bin" --sdk_root="$SDK" "${proxy_args[@]}" --licenses >/dev/null 2>&1; then
    return 0
  fi
  # sdkmanager couldn't run. Record the standard SDK license acceptance so
  # Gradle can still download what a build needs.
  log "sdkmanager couldn't accept licenses; writing the standard license file instead"
  mkdir -p "$SDK/licenses"
  [ -s "$SDK/licenses/android-sdk-license" ] ||
    printf '\n24333f8a63b6825ea9c5514f83c2829b004d1fee\n' >"$SDK/licenses/android-sdk-license"
}

install_packages() {
  local missing=()
  local pkg dir
  for pkg in "${PACKAGES[@]}"; do
    dir="$SDK/${pkg//;//}"
    [ -d "$dir" ] || missing+=("$pkg")
  done
  [ ${#missing[@]} -eq 0 ] && return 0
  log "Installing ${missing[*]}"
  if ! "$sdkmanager_bin" --sdk_root="$SDK" "${proxy_args[@]}" "${missing[@]}" >/dev/null 2>&1; then
    log "sdkmanager couldn't install everything; Gradle downloads what's missing on the first build."
  fi
}

ensure_sdk() {
  mkdir -p "$SDK" 2>/dev/null
  install_cmdline_tools || return 1
  accept_licenses
  install_packages
  return 0
}

if ! $hook_mode; then
  # Setup script: install everything now so the environment cache keeps it.
  if ensure_sdk; then
    cat >/etc/profile.d/android-sdk.sh 2>/dev/null <<EOF
export ANDROID_HOME="$SDK"
export ANDROID_SDK_ROOT="$SDK"
export PATH="\$PATH:$SDK/platform-tools:$SDK/cmdline-tools/latest/bin"
EOF
    log "Done. Android SDK at $SDK"
  else
    log "Android SDK not installed. Sessions still start; fix Allowed domains and save the environment to rerun this."
  fi
  exit 0
fi

# Hook: make sure the SDK is there, then point this session at it.
sdk_ok=true
if [ ! -d "$SDK/platforms" ] || [ ! -x "$sdkmanager_bin" ]; then
  if can_reach_google; then
    log "No Android SDK in this environment yet; installing it (about a minute)"
    ensure_sdk || sdk_ok=false
  else
    sdk_ok=false
  fi
fi

if [ -n "${CLAUDE_ENV_FILE:-}" ]; then
  {
    echo "export ANDROID_HOME=\"$SDK\""
    echo "export ANDROID_SDK_ROOT=\"$SDK\""
    echo "export PATH=\"\$PATH:$SDK/platform-tools:$SDK/cmdline-tools/latest/bin\""
  } >>"$CLAUDE_ENV_FILE"
fi

cd "$CLAUDE_PROJECT_DIR" || exit 0
if [ -f gradlew ]; then
  chmod +x gradlew 2>/dev/null
  current="$(sed -n 's/^sdk\.dir=//p' local.properties 2>/dev/null | tail -1)"
  if [ -z "$current" ]; then
    echo "sdk.dir=$SDK" >>local.properties
  elif [ "$current" != "$SDK" ] && [ ! -d "$current" ]; then
    # A path from another machine, such as a Windows PC.
    sed -i "s#^sdk\.dir=.*#sdk.dir=$SDK#" local.properties
  fi
  # Keep local.properties out of commits even if .gitignore misses it.
  if git rev-parse --git-dir >/dev/null 2>&1 && ! git check-ignore -q local.properties; then
    echo "local.properties" >>"$(git rev-parse --git-path info/exclude)"
  fi
fi

# What Claude sees at the start of the session.
if $sdk_ok; then
  echo "Android SDK is ready at $SDK (cloud session). Build with ./gradlew assembleDebug and run unit tests with ./gradlew testDebugUnitTest. There is no emulator or device here, so check changes by building and testing, and say what still needs checking on a real device."
else
  echo "No Android SDK in this cloud session: the environment doesn't allow dl.google.com, so Gradle can't build here. Don't look for other ways to get it. Push to a branch and let GitHub Actions build and test it, then check the run's result. (Adding dl.google.com to the environment's Allowed domains would let sessions build here; see the Basche1490/Clabile README.)"
fi
exit 0
