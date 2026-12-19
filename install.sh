#!/usr/bin/env bash
# FUBS Meet server installer for Ubuntu/Debian (amd64).
#
#   curl -fsSL https://raw.githubusercontent.com/sorooshrahimi-codes/fubs-meet/main/install.sh | sudo bash
#
# Options (environment variables or flags):
#   --image <file.tar.gz>   install from a downloaded image (no internet needed for the image)
#   FUBS_MIRROR=<url>       a folder that holds SHA256SUMS and the image, instead of GitHub
#   FUBS_DIR=/opt/fubs-meet where data, backups and settings are kept
set -euo pipefail

FUBS_VERSION_DEFAULT=3.0.0
REPO=sorooshrahimi-codes/fubs-meet
DIR=${FUBS_DIR:-/opt/fubs-meet}
IMAGE_FILE=""
while [ $# -gt 0 ]; do
  case "$1" in
    --image) IMAGE_FILE=$(readlink -f "$2"); shift 2 ;;
    --mirror) FUBS_MIRROR=$2; shift 2 ;;
    *) echo "Unknown option: $1" >&2; exit 2 ;;
  esac
done

say() { printf '\033[1;32m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m!!\033[0m %s\n' "$*" >&2; }
die() { printf '\033[1;31mError:\033[0m %s\n' "$*" >&2; exit 1; }

[ "$(id -u)" = 0 ] || die "run as root: curl -fsSL … | sudo bash"
[ "$(uname -m)" = x86_64 ] || die "this server is $(uname -m); FUBS Meet needs a 64-bit Intel/AMD (x86_64) server"
command -v apt-get >/dev/null || die "this installer supports Ubuntu and Debian"
. /etc/os-release
say "FUBS Meet installer on $PRETTY_NAME"

# ---- 1. Docker ---------------------------------------------------------------------
export DEBIAN_FRONTEND=noninteractive
if ! command -v docker >/dev/null; then
  say "Installing Docker (Ubuntu package docker.io)"
  apt-get update -qq
  apt-get install -y -qq docker.io curl ca-certificates >/dev/null \
    || { warn "docker.io is not available; trying get.docker.com"; curl -fsSL https://get.docker.com | sh; }
fi
command -v curl >/dev/null || apt-get install -y -qq curl ca-certificates >/dev/null
systemctl enable --now docker >/dev/null 2>&1 || service docker start || true
docker info >/dev/null 2>&1 || die "Docker is installed but not running (check: systemctl status docker)"

# ---- 2. Network tuning for audio/video (bigger UDP buffers) ------------------------
cat > /etc/sysctl.d/90-fubs-meet.conf <<'EOF'
# FUBS Meet: UDP buffers for audio and video
net.core.rmem_max = 5000000
net.core.wmem_max = 5000000
net.core.rmem_default = 1000000
net.core.wmem_default = 1000000
EOF
sysctl -q -p /etc/sysctl.d/90-fubs-meet.conf || true

# ---- 3. The command line tool -------------------------------------------------------
mkdir -p "$DIR/data"
chmod 700 "$DIR/data"
cat > "$DIR/fubs-meet.conf" <<EOF
REPO=$REPO
MIRROR=${FUBS_MIRROR:-}
EOF
cat > /usr/local/bin/fubs-meet <<'CLI'
#!/usr/bin/env bash
# FUBS Meet server command line. Run "sudo fubs-meet help".
set -euo pipefail
DIR=${FUBS_DIR:-/opt/fubs-meet}
NAME=fubs-meet
REPO=sorooshrahimi-codes/fubs-meet; MIRROR=""
[ -f "$DIR/fubs-meet.conf" ] && . "$DIR/fubs-meet.conf"
say() { printf '\033[1;32m==>\033[0m %s\n' "$*"; }
die() { printf '\033[1;31mError:\033[0m %s\n' "$*" >&2; exit 1; }
[ "$(id -u)" = 0 ] || die "run with sudo"

current() { docker inspect -f '{{.Config.Image}}' $NAME 2>/dev/null | sed 's/^fubs-meet://' || true; }
url() { # file [version]: the newest release lives in the release/ folder of the public repository
  if [ -n "$MIRROR" ]; then echo "${MIRROR%/}/$1"
  elif [ -n "${2:-}" ]; then echo "https://raw.githubusercontent.com/$REPO/v$2/release/$1"
  else echo "https://raw.githubusercontent.com/$REPO/main/release/$1"; fi
}
download() { # file version dest: whole file, or its parts listed in <file>.parts (GitHub keeps files under 100 MB)
  local list
  if ! list=$(curl -fsSL --retry 3 "$(url "$1.parts" "$2")" 2>/dev/null); then
    curl -fL --retry 3 --progress-bar -o "$3" "$(url "$1" "$2")" >&2; return
  fi
  : > "$3"
  for p in $list; do
    printf '  %s\n' "$p" >&2
    curl -fL --retry 5 --progress-bar "$(url "$p" "$2")" >> "$3" || return 1
  done
}
run() { # version
  docker rm -f $NAME >/dev/null 2>&1 || true
  docker run -d --name $NAME --network host --restart unless-stopped --init \
    ${FUBS_ULIMIT---ulimit nofile=65536:65536} --log-opt max-size=10m --log-opt max-file=5 \
    -v "$DIR/data:/data" "fubs-meet:$1" >/dev/null
}
wait_up() {
  for _ in $(seq 1 60); do
    [ "$(docker inspect -f '{{.State.Health.Status}}' $NAME 2>/dev/null)" = healthy ] && return 0
    curl -fs -o /dev/null http://127.0.0.1:3000/ && return 0
    sleep 2
  done
  docker logs --tail 40 $NAME >&2; die "the server did not start (logs above)"
}
load_image() { # file.tar.gz [SHA256SUMS] -> prints version
  local f=$1 sums=${2:-}
  if [ -n "$sums" ]; then
    (cd "$(dirname "$f")" && grep " $(basename "$f")\$" "$sums" | sha256sum -c --quiet -) || die "checksum mismatch for $(basename "$f")"
  fi
  docker load -i "$f" | sed -n 's/^Loaded image: fubs-meet:\([0-9][^ ]*\)$/\1/p' | grep -v latest | head -1
}
fetch() { # [version] -> prints version; leaves the image loaded
  local tmp; tmp=$(mktemp -d)
  trap 'rm -rf "$tmp"' RETURN
  curl -fsSL --retry 3 -o "$tmp/SHA256SUMS" "$(url SHA256SUMS "${1:-}")" || die "cannot download the release list (GitHub blocked? use FUBS_MIRROR or --image)"
  local file; file=$(awk '{print $2}' "$tmp/SHA256SUMS" | grep '^fubs-meet-.*-amd64\.tar\.gz$' | head -1)
  [ -n "$file" ] || die "no image in the release"
  local ver=${file#fubs-meet-}; ver=${ver%-amd64.tar.gz}
  if [ "$ver" = "$(current)" ] && [ "${FORCE:-}" != 1 ]; then echo "$ver"; return; fi
  printf 'Downloading %s …\n' "$file" >&2
  download "$file" "${1:-}" "$tmp/$file" || die "download failed (GitHub blocked? use FUBS_MIRROR or --image)"
  load_image "$tmp/$file" "$tmp/SHA256SUMS" >/dev/null
  echo "$ver"
}
backup() {
  if docker exec $NAME node /opt/fubs/runtime/ctl.mjs backup 2>/dev/null; then return; fi
  # Server stopped: copy the database file.
  mkdir -p "$DIR/data/backups"; local f="$DIR/data/backups/meet-$(date +%Y-%m-%dT%H-%M-%S)-offline.db"
  [ -f "$DIR/data/meet.db" ] && cp "$DIR/data/meet.db" "$f" && chmod 600 "$f" && echo "$f"
}
show_access() {
  local ip; ip=$(hostname -I | awk '{print $1}')
  echo
  echo "  Open:      https://$ip/   (self-signed certificate at first: accept the browser warning)"
  if [ -f "$DIR/data/initial-admin.txt" ]; then
    echo "  Sign in:   $(sed -n 's/^username: //p' "$DIR/data/initial-admin.txt") / $(sed -n 's/^password: //p' "$DIR/data/initial-admin.txt")"
    echo "             change the password after signing in (Account), then: sudo rm $DIR/data/initial-admin.txt"
  fi
  echo "  Then:      System → Troubleshooter, Logs, Settings (domain, HTTPS, ports), Help & apps"
  echo
}

case "${1:-help}" in
  status)
    echo "version: $(current)"; docker ps -a --filter name=^$NAME\$ --format 'container: {{.Status}}'
    curl -fs -o /dev/null http://127.0.0.1:3000/ && echo "web: answering" || echo "web: not answering" ;;
  start) docker start $NAME >/dev/null && wait_up && say "started" ;;
  stop) docker stop -t 20 $NAME >/dev/null && say "stopped" ;;
  restart) docker restart -t 20 $NAME >/dev/null && wait_up && say "restarted" ;;
  logs) docker logs --tail "${2:-200}" -f $NAME ;;
  password) docker exec $NAME node /opt/fubs/runtime/ctl.mjs password "${2:-admin}"
    echo "All sessions of this account were signed out." ;;
  users) docker exec $NAME node /opt/fubs/runtime/ctl.mjs users ;;
  backup) f=$(backup) && say "backup: $f" ;;
  backups) ls -lh "$DIR/data/backups" ;;
  restore)
    [ -n "${2:-}" ] || { ls -1 "$DIR/data/backups"; die "usage: sudo fubs-meet restore <file from the list above>"; }
    src=$2; [ -f "$src" ] || src="$DIR/data/backups/$2"; [ -f "$src" ] || die "no such backup: $2"
    say "Saving the current database first"; backup || true
    docker stop -t 20 $NAME >/dev/null || true
    cp "$src" "$DIR/data/meet.db.restore" && rm -f "$DIR/data/meet.db-wal" "$DIR/data/meet.db-shm"
    mv "$DIR/data/meet.db.restore" "$DIR/data/meet.db"; chmod 600 "$DIR/data/meet.db"
    docker start $NAME >/dev/null && wait_up && say "restored $(basename "$src")" ;;
  update)
    from=$(current)
    if [ "${2:-}" = --image ]; then ver=$(load_image "$(readlink -f "$3")"); else ver=$(fetch "${2:-}"); fi
    [ -n "$ver" ] || die "could not read the image version"
    if [ "$ver" = "$from" ] && [ "${FORCE:-}" != 1 ]; then say "already up to date ($ver)"; exit 0; fi
    say "Backup before updating"; backup || true
    say "Updating $from → $ver"
    run "$ver"; wait_up
    [ -n "$from" ] && [ "$from" != "$ver" ] && docker rmi "fubs-meet:$from" >/dev/null 2>&1 || true
    say "updated to $ver (to go back: sudo fubs-meet rollback $from)" ;;
  rollback)
    [ -n "${2:-}" ] || die "usage: sudo fubs-meet rollback <version>"
    docker image inspect "fubs-meet:$2" >/dev/null 2>&1 || FORCE=1 fetch "$2" >/dev/null
    run "$2"; wait_up; say "running $2" ;;
  info) show_access ;;
  uninstall)
    read -r -p "Remove the server container and image? Data in $DIR stays. [y/N] " a; [ "$a" = y ] || exit 0
    docker rm -f $NAME >/dev/null 2>&1 || true; docker images -q fubs-meet | xargs -r docker rmi -f >/dev/null
    rm -f /usr/local/bin/fubs-meet; say "removed. Data kept in $DIR (delete it yourself if you want)" ;;
  _run) run "$2"; wait_up ;;
  _load) load_image "$2" "${3:-}" ;;
  _fetch) fetch "${2:-}" ;;
  *) cat <<'EOF'
FUBS Meet server
  sudo fubs-meet status             version and health
  sudo fubs-meet info               address and first sign-in
  sudo fubs-meet logs [lines]       follow the server log
  sudo fubs-meet restart | stop | start
  sudo fubs-meet password [user]    set a new random password (default: admin)
  sudo fubs-meet users              list accounts
  sudo fubs-meet update [version]   back up, then install the latest (or given) version
  sudo fubs-meet update --image f   update from a downloaded image file
  sudo fubs-meet rollback <version> go back to an earlier version
  sudo fubs-meet backup | backups   make / list database backups (kept: 14)
  sudo fubs-meet restore <file>     restore a backup
  sudo fubs-meet uninstall          remove the container (keeps data)
EOF
  ;;
esac
CLI
chmod 755 /usr/local/bin/fubs-meet

# ---- 4. The image ---------------------------------------------------------------------
if [ -n "$IMAGE_FILE" ]; then
  say "Loading $IMAGE_FILE"
  sums=""; [ -f "$(dirname "$IMAGE_FILE")/SHA256SUMS" ] && sums="$(dirname "$IMAGE_FILE")/SHA256SUMS"
  VER=$(fubs-meet _load "$IMAGE_FILE" "$sums")
else
  say "Downloading FUBS Meet"
  VER=$(FORCE=1 fubs-meet _fetch "$FUBS_VERSION_DEFAULT")
fi
[ -n "$VER" ] || die "could not load the image"

# ---- 5. Firewall on this server (ufw), if it is on ----------------------------------
if command -v ufw >/dev/null && ufw status | grep -q "Status: active"; then
  say "Opening ports in ufw"
  for p in 80/tcp 443/tcp 7881/tcp 7882/udp 3478/udp 5349/tcp; do ufw allow "$p" comment "FUBS Meet" >/dev/null; done
fi

# ---- 6. Ports in use? -------------------------------------------------------------------
if docker ps -q --filter name=^fubs-meet\$ | grep -q .; then :; else
  busy=$(ss -Hltnu 2>/dev/null | awk '{print $1" "$5}' | grep -E '(tcp .*:(80|443|7881|2019|3000|7880)|udp .*:(7882|3478))$' || true)
  [ -n "$busy" ] && warn "these ports are already used on this server (stop that service or change ports later in the panel):"$'\n'"$busy"
fi

# ---- 7. Start -------------------------------------------------------------------------
say "Starting FUBS Meet $VER"
fubs-meet _run "$VER"
for _ in $(seq 1 30); do [ -f "$DIR/data/initial-admin.txt" ] || [ -f "$DIR/data/meet.db" ] && break; sleep 1; done
say "FUBS Meet $VER is running"
fubs-meet info
echo "  Manage:    sudo fubs-meet help"
