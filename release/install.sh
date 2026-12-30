#!/usr/bin/env bash
# FUBS Meet server installer for Ubuntu/Debian (amd64).
#
#   curl -fsSL https://raw.githubusercontent.com/sorooshrahimi-codes/fubs-meet/main/install.sh | sudo bash
#
# Run it again at any time: data, settings and accounts in /opt/fubs-meet/data are kept.
# Options (environment variables or flags):
#   --image <file.tar.gz>   install from a downloaded image (no internet needed for the image)
#   FUBS_MIRROR=<url>       a copy of the release/ folder (web address), instead of GitHub
#   FUBS_DIR=/opt/fubs-meet where data, backups and settings are kept
set -euo pipefail

FUBS_VERSION_DEFAULT=5.4.3
REPO=sorooshrahimi-codes/fubs-meet
DIR=${FUBS_DIR:-/opt/fubs-meet}
IMAGE_FILE=""
HOST_ONLY=""
LIC_EMAIL=${FUBS_EMAIL:-}
LIC_ORG=${FUBS_ORG:-}
while [ $# -gt 0 ]; do
  case "$1" in
    --image) IMAGE_FILE=$(readlink -f "$2"); shift 2 ;;
    --mirror) FUBS_MIRROR=$2; shift 2 ;;
    --email) LIC_EMAIL=$2; shift 2 ;; # for installations by script: asks for the license key right away
    --org) LIC_ORG=$2; shift 2 ;;
    --host-only) HOST_ONLY=1; shift ;; # refresh the command line tool and the updater only (used by updates)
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

if [ -z "$HOST_ONLY" ]; then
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
fi

# ---- 2. Network tuning for audio/video (bigger UDP buffers) ------------------------
cat > /etc/sysctl.d/90-fubs-meet.conf <<'EOF'
# FUBS Meet: UDP buffers for audio and video
net.core.rmem_max = 5000000
net.core.wmem_max = 5000000
net.core.rmem_default = 1000000
net.core.wmem_default = 1000000
# Web pages, signalling and media over TCP on lines that lose packets: BBR does not slow down at every loss
-net.core.default_qdisc = fq
-net.ipv4.tcp_congestion_control = bbr
-net.ipv4.tcp_notsent_lowat = 131072
EOF
modprobe tcp_bbr 2>/dev/null || true
sysctl -q -p /etc/sysctl.d/90-fubs-meet.conf 2>/dev/null || true

# ---- 3. The command line tool -------------------------------------------------------
mkdir -p "$DIR/data"
chmod 700 "$DIR/data"
[ -z "${FUBS_MIRROR:-}" ] && [ -f "$DIR/fubs-meet.conf" ] && FUBS_MIRROR=$(sed -n 's/^MIRROR=//p' "$DIR/fubs-meet.conf")
[ -z "${FUBS_SECOND:-}" ] && [ -f "$DIR/fubs-meet.conf" ] && FUBS_SECOND=$(sed -n 's/^SECOND=//p' "$DIR/fubs-meet.conf")
cat > "$DIR/fubs-meet.conf" <<EOF
REPO=$REPO
MIRROR=${FUBS_MIRROR:-}
SECOND=${FUBS_SECOND:-}
EOF
cat > /usr/local/bin/fubs-meet <<'CLI'
#!/usr/bin/env bash
# FUBS Meet server command line. Run "sudo fubs-meet help".
set -euo pipefail
DIR=${FUBS_DIR:-/opt/fubs-meet}
NAME=fubs-meet
REPO=sorooshrahimi-codes/fubs-meet; MIRROR=""; SECOND=""
[ -f "$DIR/fubs-meet.conf" ] && . "$DIR/fubs-meet.conf"
# From a file chosen in the panel: the folder is written by the app, so everything in it is checked like a download (signature, then every sum).
[ -z "${FUBS_BOX:-}" ] || MIRROR="file://$DIR/data/update/box"
say() { printf '\033[1;32m==>\033[0m %s\n' "$*"; st running "$*"; }
PH="" HAVE=0 NEED=0 WHY="" # for the panel: which step an update is at (look, load, unpack, backup, soon, start, check), bytes; why a download failed
BAR=""
die() { [ -z "$BAR" ] || { kill "$BAR" 2>/dev/null; wait "$BAR" 2>/dev/null || true; }; printf '\033[1;31mError:\033[0m %s\n' "$*" >&2; st failed "$*"; exit 1; }
# Writes its input to a file the app can read. The app owns that folder: the text is written outside it and moved in,
# so a link the app may have put there is replaced, never followed.
for_app() { # name
  local u="$DIR/data/update" t; mkdir -p "$u" && [ ! -L "$DIR/data" ] && [ ! -L "$u" ] || { cat > /dev/null; return 1; }
  t=$(mktemp "$DIR/.app.XXXXXX") && cat > "$t" && chmod 644 "$t" && mv -fT "$t" "$u/$1" || { rm -f "$t"; return 1; }
}
# Progress for the web panel (Maintenance → Updates) while an update runs from there.
OP="" # update or back, while one runs
st() {
  local m op=$OP; m=$(printf '%s' "$2" | tr -d '"\\' | tr '\n' ' ' | cut -c1-300)
  case $1 in done|failed|rolledback) history "$1" "$m" ;; esac
  [ -n "${FUBS_STATUS:-}" ] || return 0
  printf '{"op":"'"$op"'","state":"%s","step":"%s","phase":"%s","have":%s,"need":%s,"from":"%s","to":"%s","at":%s}\n' "$1" "$m" "$PH" "${HAVE:-0}" "${NEED:-0}" "${from:-}" "${ver:-}" "$(date +%s%3N)" | for_app status.json || true
}
# What was installed when, from which version to which, and how it went; which versions and full copies are here. The panel
# shows it. In the folder of the host: the app reads it and cannot change it.
HOST=${FUBS_HOST_DIR:-/var/lib/fubs-meet-host}
history() { # state, words
  [ -n "$OP" ] && [ "$OP" != ready ] || return 0 # a download that is only kept ready changes nothing
  mkdir -p "$HOST"
  printf '{"t":%s,"op":"%s","state":"%s","from":"%s","to":"%s","by":"%s","ask":%s,"copy":"%s","step":"%s"}\n' "$(date +%s%3N)" "$OP" "$1" "${from:-}" "${ver:-}" \
    "${FUBS_BY:-$([ -n "${FUBS_STATUS:-}" ] && echo panel || echo terminal)}" "${FUBS_ASK:-0}" "$(basename "${snap:-}")" "$2" >> "$HOST/updates.jsonl" || true
  [ "$(wc -l < "$HOST/updates.jsonl")" -le 600 ] || { tail -n 500 "$HOST/updates.jsonl" > "$HOST/updates.tmp" && mv -f "$HOST/updates.tmp" "$HOST/updates.jsonl"; }
  OP=""; facts
}
facts() {
  mkdir -p "$HOST"; local f v b c="" i="" t last=""
  # Before this list existed the full copies made before every update say what happened.
  if [ ! -e "$HOST/updates.jsonl" ]; then
    for f in "$DIR"/snapshots/fubs-meet-*-before-[0-9]*.tar.gz; do
      [[ $(basename "$f") =~ ^fubs-meet-([0-9-]{10})T([0-9]{2})-([0-9]{2})-([0-9]{2})-before-([0-9.]+)\.tar\.gz$ ]] || continue
      v=${BASH_REMATCH[5]}; t=$(date -d "${BASH_REMATCH[1]} ${BASH_REMATCH[2]}:${BASH_REMATCH[3]}:${BASH_REMATCH[4]}" +%s) || continue
      printf '{"t":%s000,"op":"update","state":"unknown","from":"%s","to":"%s","by":"","ask":0,"copy":"%s","step":""}\n' "$t" "$last" "$v" "$(basename "$f")"; last=$v
    done > "$HOST/updates.jsonl"
  fi
  while IFS=' ' read -r v b; do [[ $v =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || continue; i="$i${i:+,}{\"v\":\"$v\",\"bytes\":$(docker image inspect -f '{{.Size}}' "fubs-meet:$v" 2>/dev/null || echo 0)}"; done < <(docker images --format '{{.Tag}} x' fubs-meet 2>/dev/null)
  for f in "$DIR"/snapshots/fubs-meet-*.tar.gz; do [[ $(basename "$f") =~ ^[A-Za-z0-9._-]+$ ]] && [ -f "$f" ] || continue; c="$c${c:+,}{\"f\":\"$(basename "$f")\",\"bytes\":$(stat -c %s "$f"),\"t\":$(stat -c %Y "$f")000}"; done
  printf '{"back":1,"images":[%s],"copies":[%s]}\n' "$i" "$c" > "$HOST/versions.tmp" && mv -f "$HOST/versions.tmp" "$HOST/versions.json"
  chmod 644 "$HOST/versions.json" "$HOST/updates.jsonl"
}
prune_images() { # this version, the one before it, and as many older ones as the owner wants (Maintenance → Updates)
  local n; n=$(head -c 2 "$DIR/data/update/keep" 2>/dev/null | tr -dc 1-5 | head -c 1) || true; n=${n:-2}
  docker images --format '{{.Tag}}' fubs-meet | grep -E '^[0-9]+\.[0-9]+\.[0-9]+$' | grep -vxF -e "$1" -e "${2:-none}" | sort -rV | tail -n "+$n" | xargs -r -I{} docker rmi "fubs-meet:{}" >/dev/null 2>&1 || true
}
[ "$(id -u)" = 0 ] || die "run with sudo"

current() { docker inspect -f '{{.Config.Image}}' $NAME 2>/dev/null | sed 's/^fubs-meet://' || true; }
url() { # file [version]: the newest release lives in the release/ folder of the public repository
  local raw=${FUBS_RAW:-https://raw.githubusercontent.com}
  if [ -n "$MIRROR" ]; then echo "${MIRROR%/}/$1"
  elif [ -n "${2:-}" ]; then echo "$raw/$REPO/${REF:-v$2}/release/$1"
  else echo "$raw/$REPO/main/release/$1"; fi
}
# When the line to GitHub is cut, every second try goes to the website of the program, which passes the same files on. Only for the
# newest release and never beside a copy of the owner's own; signature and sums are checked as always. SECOND=no in fubs-meet.conf: never.
other() { # url, number of the try: the address for this try
  local s=${FUBS_SECOND:-${SECOND:-https://meet.fubstech.com/release}}
  if [ $(($2 % 2)) = 0 ] && [ -z "$MIRROR" ] && [ "$s" != no ] && [ "$REPO" = sorooshrahimi-codes/fubs-meet ] && [[ $1 == */"$REPO"/main/release/* ]]; then echo "${s%/}/${1##*/}"; else echo "$1"; fi
}
# Lines that come and go: every download is tried four times, a little later each time, and in turn with IPv4 only and through
# the running server, which often gets through when this machine's own tool does not. WHY then holds the reason in plain words.
why() { # exit code of curl, its last words
  case $1 in
    5|6) echo "the name ${3:-} cannot be found: check the DNS of this server" ;; 7) echo "the connection to ${3:-} was refused or there is no way out: check the firewall and the gateway" ;;
    28) echo "${3:-} did not answer in time: the line is slow or filtered" ;; 35|52|55|56|16|18|92) echo "the connection to ${3:-} was cut: a filter or firewall in between, or a bad line" ;;
    60|77|51) echo "the certificate of ${3:-} is not trusted here: check the clock of this server and whether a firewall opens HTTPS" ;; 22) echo "${3:-} answered with an error ($(printf '%s' "$2" | tail -1 | tr -dc '0-9' | tail -c 3))" ;;
    23) echo "the disk is full" ;; *) echo "curl error $1" ;;
  esac
}
get() { # url file [options of curl]: a small file
  local first=$1 u f=$2 n rc e host; shift 2
  for n in $(seq "${TRIES:-4}"); do
    u=$(other "$first" "$n"); host=$(printf '%s' "$u" | sed -E 's#^[a-z]+://([^/:]+).*#\1#')
    rc=0; e=$(curl -fsSL --connect-timeout 15 --max-time 120 $([ $((n % 2)) = 1 ] || echo -4) "$@" -o "$f" "$u" 2>&1 >/dev/null) || rc=$?
    [ $rc = 0 ] && return 0
    WHY=$(why $rc "$e" "$host"); [ $rc != 22 ] || [ "$u" != "$first" ] || case "$e" in *" 404"*|*" 403"*) return 1 ;; esac
    if [ $n -ge 2 ] && docker exec $NAME node -e 'fetch(process.argv[1],{signal:AbortSignal.timeout(60000)}).then(async(r)=>{if(!r.ok)process.exit(1);process.stdout.write(Buffer.from(await r.arrayBuffer()))}).catch(()=>process.exit(1))' "$u" > "$f" 2>/dev/null && [ -s "$f" ]; then return 0; fi
    [ $n = "${TRIES:-4}" ] || sleep "${FUBS_WAIT:-$((n * 4))}"
  done
  return 1
}
download() { # file version dest: whole file, or its parts listed in <file>.parts (GitHub keeps files under 100 MB)
  local list
  if get "$(url "$1.parts" "$2")" "$DL/parts"; then list=$(cat "$DL/parts"); else
    curl -fL --connect-timeout 15 --retry 3 --progress-bar -o "$3" "$(url "$1" "$2")" >&2; return
  fi
  : > "$3"
  for p in $list; do
    printf '  %s\n' "$p" >&2
    curl -fL --retry 5 --progress-bar "$(url "$p" "$2")" >> "$3" || return 1
  done
}
# Written once, as root, the first time this software ever runs on this machine — outside $DIR, so
# deleting $DIR, "fubs-meet uninstall", or running the installer again does not move the trial's start
# date. Mounted into the container read-only; the app can read it but never write or delete it.
ANCHOR_DIR=/var/lib/fubs-meet-trial
# What this tool tells the panel about the disks. Outside $DIR/data, so the app can read it but not change it.
ensure_trial_anchor() {
  mkdir -p "$ANCHOR_DIR"; chmod 700 "$ANCHOR_DIR"
  [ -f "$ANCHOR_DIR/trial.json" ] && return 0
  printf '{"first_seen":%s}\n' "$(date +%s%3N)" > "$ANCHOR_DIR/trial.json.tmp"
  chmod 400 "$ANCHOR_DIR/trial.json.tmp"; mv "$ANCHOR_DIR/trial.json.tmp" "$ANCHOR_DIR/trial.json"
}
# The command line in the panel ends with the server, and with it everything that runs on it. So what stops the server must not run on it.
panel_shell() { # also behind sudo, which hides the mark
  [ -z "${FUBS_PANEL_SHELL:-}" ] || return 0
  local p=$$ _; for _ in $(seq 12); do
    p=$(awk '/^PPid:/ { print $2 }' "/proc/$p/status" 2>/dev/null) && [ "${p:-0}" -gt 1 ] || return 1
    ! grep -qzx 'FUBS_PANEL_SHELL=1' "/proc/$p/environ" 2>/dev/null || return 0
  done; return 1
}
by_itself() { # the same command as a service of the system, with the same way out to the internet
  local e=() k; for k in http_proxy https_proxy all_proxy no_proxy HTTP_PROXY HTTPS_PROXY ALL_PROXY NO_PROXY; do [ -z "${!k:-}" ] || e+=(--setenv="$k=${!k}"); done
  systemd-run --quiet --collect --unit="fubs-meet-hand-$$" --setenv=PATH="$PATH" --setenv=FUBS_YES=1 "${e[@]}" /usr/local/bin/fubs-meet "$@" || die "could not start it"
  say "It runs by itself. This window closes when the server restarts; the panel shows how it went (System → Updates)"; exec journalctl -fn 100 -o cat -u "fubs-meet-hand-$$"
}
run() { # version
  if panel_shell; then setsid -w /usr/local/bin/fubs-meet _run "$1" </dev/null >/dev/null 2>&1; return; fi # a disk, for example: asks questions, so it runs in the window
  ensure_trial_anchor; mkdir -p "$HOST"
  docker stop -t 20 $NAME >/dev/null 2>&1 || true # running recordings are closed properly
  docker rm -f $NAME >/dev/null 2>&1 || true
  # A second disk for recordings (sudo fubs-meet recordings <folder>). The mark tells the server that the disk is there.
  # The program gets only the rights it needs: files of its own folders, ports below 1024, its own processes.
  local rec=(); [ -s "$DIR/recordings.path" ] && rec=(-v "$(cat "$DIR/recordings.path"):/recordings")
  docker run -d --name $NAME --network host --restart unless-stopped --init \
    ${FUBS_ULIMIT---ulimit nofile=65536:65536} --log-opt max-size=10m --log-opt max-file=5 \
    ${FUBS_CAPS---cap-drop ALL --cap-add CHOWN --cap-add DAC_OVERRIDE --cap-add FOWNER --cap-add KILL --cap-add NET_BIND_SERVICE} \
    -v "$DIR/data:/data" -v "$ANCHOR_DIR:/hostanchor:ro" -v "$HOST:/hostinfo:ro" "${rec[@]}" "fubs-meet:$1" >/dev/null
  # The panel works out from this list how much an update will download.
  layers_of "fubs-meet:$1" | for_app layers || true
}
up() { # true once the new container answers and keeps answering
  local ok=0
  for _ in $(seq 1 60); do
    if curl -fs -o /dev/null http://127.0.0.1:3000/ && [ "$(docker inspect -f '{{.State.Running}}' $NAME 2>/dev/null)" = true ]; then
      ok=$((ok + 1)); [ $ok -ge 3 ] && return 0
    else ok=0; fi
    sleep 2
  done
  return 1
}
wait_up() { up || { docker logs --tail 40 $NAME >&2; die "the server did not start (logs above)"; }; }
refresh_tools() { # newest command line tool and updater from the release, so every update can improve them too
  local t; t=$(mktemp)
  PH=look; st running "Looking for the newest release"
  if TRIES=2 get "$(url install.sh)" "$t" && head -1 "$t" | grep -q bash && grep -q 'host-only' "$t"; then
    # It runs as root: only when it is the one of a signed release.
    if [ "${FUBS_UNSIGNED:-}" = 1 ] || { TRIES=2 get "$(url SHA256SUMS)" "$t.sums" && TRIES=2 get "$(url SHA256SUMS.sig)" "$t.sig" --max-filesize 10000 && genuine "$t.sums" "$t.sig" && grep -q "^$(sum_of "$t")  install\.sh\$" "$t.sums"; }; then
      bash "$t" --host-only >/dev/null 2>&1 || true
    fi
  fi
  rm -f "$t" "$t.sums" "$t.sig"
}
update() { # [version]: back up, load the new image, switch, check; go back automatically if it does not start
  from=$(current); OP=update; PH=look; ver="${1:-}"; snap=""
  if [ "$ver" = --image ]; then ver=""; ver=$(load_image "$(readlink -f "$2")"); else say "Checking the newest release"; ver=$(fetch "${1:-}"); fi
  [ -n "$ver" ] || die "could not read the image version"
  if [ "$ver" = "$from" ] && [ "${FORCE:-}" != 1 ]; then OP=""; say "already up to date ($ver)"; st done "Already up to date ($ver)"; return 0; fi
  PH=backup; say "Backup before updating"; backup >/dev/null || true
  snap=$(snapshot "before-$ver") && say "full copy: $snap" || snap=""
  # Whoever is in a meeting or on the panel reads it before the server goes away.
  if [ -n "${FUBS_STATUS:-}" ] && [ -n "$from" ]; then PH=soon; st running "The server restarts in a few seconds"; sleep "${FUBS_SOON:-12}"; fi
  PH=start; say "Switching $from → $ver (meetings reconnect by themselves)"
  run "$ver"; PH=check; st running "Checking the new version"
  if up; then
    prune_images "$ver" "$from"
    say "updated to $ver (to go back: sudo fubs-meet rollback $from)"; st done "Updated $from → $ver"
    return 0
  fi
  docker logs --tail 80 $NAME 2>&1 | for_app "failed-$ver.log" || true
  [ -n "$from" ] || die "version $ver did not start (log: $DIR/data/update/failed-$ver.log)"
  printf 'Version %s did not start; going back to %s\n' "$ver" "$from" >&2
  run "$from"; up || true
  st rolledback "Version $ver did not start, so $from was started again. Nothing was lost. Log: data/update/failed-$ver.log"
  exit 1
}
put_back() { # full copy: everything in it takes the place of what is there; the server is stopped
  docker stop -t 20 $NAME >/dev/null 2>&1 || true
  rm -f "$DIR/data/meet.db-wal" "$DIR/data/meet.db-shm"; tar -C "$DIR" -xzf "$1"
}
back() { # version [full copy]: go back to an earlier version; with a full copy also to the data of that day
  local old=""; from=$(current); OP=back; ver=$1; snap=""
  [ "$ver" != "$from" ] || { OP=""; die "version $ver is running already"; }
  if [ -n "${2:-}" ]; then old="$DIR/snapshots/$(basename "$2")"; [ -f "$old" ] && gzip -t "$old" 2>/dev/null || die "this full copy is not there or damaged: $(basename "$2")"; fi
  docker image inspect "fubs-meet:$ver" >/dev/null 2>&1 || { [ -z "${FUBS_STATUS:-}" ] || die "version $ver is not on this server any more"; FORCE=1 fetch "$ver" >/dev/null; }
  PH=backup; say "Full copy of now, before going back"; snap=$(snapshot "before-$ver-back") && say "full copy: $snap" || snap=""
  [ -z "$old" ] || [ -n "$snap" ] || die "no full copy of now could be made; nothing was changed"
  [ -z "$old" ] || [ -f "$old" ] || die "this full copy is not there any more"
  # Versions before 4.9 do not know the stronger storage of passwords that begins two weeks after the update.
  [ "$(printf '%s\n4.9.0\n' "$ver" | sort -V | head -1)" = 4.9.0 ] || say "If a password is not accepted after this: sudo fubs-meet password"
  if [ -n "${FUBS_STATUS:-}" ]; then PH=soon; st running "The server restarts in a few seconds"; sleep "${FUBS_SOON:-12}"; fi
  PH=start; say "Going back $from → $ver"
  [ -z "$old" ] || put_back "$old" || true
  run "$ver"; PH=check; st running "Checking the version"
  if up; then say "running $ver"; st done "Back from $from to $ver"; return 0; fi
  docker logs --tail 80 $NAME 2>&1 | for_app "failed-$ver.log" || true
  printf 'Version %s did not start; %s is started again\n' "$ver" "$from" >&2
  [ -z "$old" ] || put_back "$snap" || true
  run "$from"; up || true
  st rolledback "Version $ver did not start, so $from was started again. Nothing was lost."; exit 1
}
load_image() { # file.tar.gz [SHA256SUMS that was checked already] -> prints version
  local f=$1 sums=${2:-}
  # From a file: SHA256SUMS and SHA256SUMS.sig of the release lie beside it.
  if [ -z "$sums" ]; then sums=$(dirname "$f")/SHA256SUMS; must_be_genuine "$sums" "$sums.sig" "This file (SHA256SUMS and SHA256SUMS.sig of the release belong beside it)"; [ -s "$sums" ] || sums=""; fi
  if [ -n "$sums" ]; then
    (cd "$(dirname "$f")" && grep " $(basename "$f")\$" "$sums" | sha256sum -c --quiet -) || die "checksum mismatch for $(basename "$f")"
  fi
  docker load -i "$f" | sed -n 's/^Loaded image: fubs-meet:\([0-9][^ ]*\)$/\1/p' | grep -v latest | head -1
}
# ---- downloading a release: only the image layers this server does not have ----
# <release>.layers names every part of the image file in order: sha256, bytes, number, layer id ("-": always needed),
# bytes unpacked. The parts joined are the whole image file. For a layer that is already on this server its parts are
# left out, and the copy that "docker save" gives takes their place. Every part and every copy is checked by SHA-256.
DL="$DIR/download"
layers_of() { docker image inspect -f '{{range .RootFS.Layers}}{{println .}}{{end}}' "$@" 2>/dev/null | sed -n 's/^sha256:\([0-9a-f]\{64\}\)$/\1/p' | sort -u; }
sum_of() { sha256sum "$1" 2>/dev/null | cut -d' ' -f1; }
free_bytes() { df -PB1 "$DL" | awk 'NR == 2 { print $4 }'; }
mb() { echo "$((($1 + 999999) / 1000000)) MB"; }
get_part() { # url sha256 bytes: into $DL/<sha256>; an interrupted download continues where it stopped, also after a new start
  local f="$DL/$2" n rc u bad="" show=-sS; [ "$3" -lt 1000000 ] || show=--progress-bar
  [ "$(sum_of "$f")" = "$2" ] && return 0
  for n in 1 2 3 4 5 6; do
    [ $n = 1 ] || sleep "${FUBS_WAIT:-$((n * 3))}"
    u=$(other "$1" "$n")
    # Less than 1 kB a second for 40 seconds: the line is dead, a new connection goes on where this one stopped.
    rc=0; curl -fL --connect-timeout 15 --speed-limit 1000 --speed-time "${FUBS_STALL:-40}" $([ $((n % 2)) = 1 ] || echo -4) --retry 2 -C - $show -o "$f.part" "$u" >&2 || rc=$?
    # This machine's own tool gets nothing through: the running server fetches the rest.
    if [ $rc != 0 ] && [ $n -ge 2 ] && [ "$(stat -c %s "$f.part" 2>/dev/null || echo 0)" -lt "$3" ]; then
      touch "$f.part"; docker exec $NAME node -e 'const [u,n]=process.argv.slice(1);(async()=>{const r=await fetch(u,{headers:+n?{range:"bytes="+n+"-"}:{}});if(r.status!==(+n?206:200))process.exit(1);for await(const b of r.body)if(!process.stdout.write(b))await new Promise((k)=>process.stdout.once("drain",k))})().catch(()=>process.exit(1))' "$u" "$(stat -c %s "$f.part")" >> "$f.part" 2>/dev/null || true
    fi
    [ $rc = 0 ] || WHY=$(why $rc "" "$(printf '%s' "$u" | sed -E 's#^[a-z]+://([^/:]+).*#\1#')")
    [ "$(sum_of "$f.part")" = "$2" ] && { mv "$f.part" "$f"; return 0; }
    # Keep only the beginning of a file whose connection broke.
    if [ $rc = 0 ] || [ $rc = 22 ] || [ $rc = 33 ] || [ "$(stat -c %s "$f.part" 2>/dev/null || echo 0)" -ge "$3" ]; then rm -f "$f.part"; fi
    [ $rc != 0 ] || bad=$((${bad:-0} + 1)); [ "${bad:-0}" -lt 3 ] || break # whole, and wrong each time
  done
  [ -z "$bad" ] || die "checksum mismatch for $(basename "$1"): the file was refused, nothing was changed"
  die "download failed: $WHY. Nothing was changed. Start it again to continue where it stopped."
}
own_layers() { # list: fills $DL/own with the layers of the list that images on this server have, one file per layer id
  local img id f found imgs=()
  sort -u "$1" > "$DL/wanted"
  for img in $(docker images --format '{{.Tag}}' fubs-meet | grep -E '^[0-9A-Za-z._-]+$' | sort -rVu); do
    found=$(layers_of "fubs-meet:$img" | comm -12 - "$DL/wanted")
    [ -n "$found" ] || continue
    imgs+=("fubs-meet:$img"); comm -23 "$DL/wanted" <(printf '%s\n' "$found") > "$DL/wanted.tmp"; mv "$DL/wanted.tmp" "$DL/wanted"
  done
  [ ${#imgs[@]} -gt 0 ] || return 0
  printf 'Reading the parts that are already on this server …\n' >&2
  mkdir -p "$DL/saved" "$DL/own"
  docker save "${imgs[@]}" 2>/dev/null | tar -xf - -C "$DL/saved" --no-same-owner 2>/dev/null || true # whatever is missing is downloaded
  while IFS= read -r -d '' f; do # packed or not, depending on how this Docker stores images
    id=$(gzip -dcf "$f" 2>/dev/null | sha256sum | cut -d' ' -f1)
    grep -qxF "$id" "$1" && mv "$f" "$DL/own/$id"
  done < <(find "$DL/saved" -type f -size +8k -print0)
  rm -rf "$DL/saved"
}
join_image() { # list: the whole image file, unpacked
  local sha bytes no id raw last="" run=()
  while read -r sha bytes no id raw; do
    if [ -f "$DL/own/$id" ]; then
      [ ${#run[@]} = 0 ] || cat "${run[@]}" | gzip -dc || return 1
      run=(); [ "$id" = "$last" ] || gzip -dcf "$DL/own/$id" || return 1
      last=$id
    else run+=("$DL/$sha"); fi
  done < "$1"
  [ ${#run[@]} = 0 ] || cat "${run[@]}" | gzip -dc
}
# ---- signature of a release ----
# SHA256SUMS holds the sum of every file of a release and SHA256SUMS.sig the signature of its maker. Whoever changes a file on the way,
# in a copy of the folder or in the public repository itself cannot sign it, and such a release is refused.
RELEASE_KEY=${FUBS_RELEASE_KEY:-"-----BEGIN PUBLIC KEY-----
MIICIjANBgkqhkiG9w0BAQEFAAOCAg8AMIICCgKCAgEA0VAJe4SNcW3KQct9s7A4
2mJ/S0/GTdMNsMXeTihI8eY6Lzkw/Pbd3OmpnxsPfytHe+QFIQtw4mguWAQSnQXa
dKxYM/C/VRz2I4LEsgwTzxMpsFVMWLopGACLCmz3PKkRwI/J4olTMiYCqSOzEQuN
J3NDd74XhwsfnNLUWxl/k+reBx38uR7rf0Jv2Fa6Ixg+CqcJzJjI6eYMLIqPUkxX
49fJ9MOvqwwYFB1aFBmNG5F3+Obqf2FvIVfChgnoEGzpcRig1Q9Hg7/ddaY0zj+p
iwsl1LD/lDCjCuU73sRQikgD4iE9MqMpRUYJowK4nfnv1T6CnlSFXubAQJOBpB9m
xBnPvfAWwfHt/UjRZrAX5v6NwbS0lHnWA/tOEy7LbksGzddiUwW+H1m969/zyIgC
qzgseZQaEVI3zimmjbbyPzSk5DxGNcw/EzKyeBRtRkJOz6JCH38L1pK5t1GIF7Qf
hUcZm1j8NpgCiZOX8KfLwirmQu7Kf+onPzmXA/2XqtmB7n4n0LHq5n4eGlmDpABC
p5X5Yk8jmQhFqH5Z5Urw/SqcSNuHzWLl2a46zIb4oKA1qgNW/J6Pbih+UGgBLBZb
SoE28Mo4HLBakAvRHwVIrl4nv6SHZ/4xneCPP8YxqXCC8lyaU0K96hmLz3yucQSp
BwQ1eyUYBF2AUEZVsXzarm0CAwEAAQ==
-----END PUBLIC KEY-----"}
genuine() { # file, signature. 0: signed by the maker; 1: not; 2: nothing on this machine can check it
  local k rc=0; [ -s "$1" ] && [ -s "$2" ] || return 1
  if command -v openssl >/dev/null; then
    k=$(mktemp); printf '%s\n' "$RELEASE_KEY" > "$k"; openssl dgst -sha256 -verify "$k" -signature "$2" "$1" >/dev/null 2>&1 || rc=1; rm -f "$k"; return $rc
  fi
  [ "$(docker inspect -f '{{.State.Running}}' $NAME 2>/dev/null)" = true ] || return 2
  { base64 -w0 < "$2"; echo; cat "$1"; } | docker exec -i -e K="$RELEASE_KEY" $NAME node -e 'const b=require("fs").readFileSync(0),i=b.indexOf(10);process.exit(require("crypto").verify("sha256",b.subarray(i+1),process.env.K,Buffer.from(b.subarray(0,i).toString(),"base64"))?0:1)' 2>/dev/null || rc=1
  return $rc
}
must_be_genuine() { # file, signature, what it is
  local rc=0; genuine "$1" "$2" || rc=$?
  [ $rc != 0 ] || return 0
  if [ "${FUBS_UNSIGNED:-}" = 1 ]; then printf 'Warning: %s has no valid signature; accepted because of FUBS_UNSIGNED=1\n' "$3" >&2; return 0; fi
  if [ $rc = 2 ]; then printf 'Note: openssl is not installed here, so only the checksums are checked\n' >&2; return 0; fi
  die "$3 is not signed by the maker of FUBS Meet: somebody may have changed it. It was refused and nothing was changed"
}
fetch_layers() { # version, SHA256SUMS, release asked for: leaves the image loaded. False: this release has no usable list
  local name="fubs-meet-$1-amd64" list="$DL/list" own sha bytes no id raw all left got n
  grep -q "^[0-9a-f]\{64\}  $name\.layers\$" "$2" || return 1
  get "$(url "$name.layers" "$3")" "$DL/$name.layers" --max-filesize 1000000 || return 1
  (cd "$DL" && grep "^[0-9a-f]\{64\}  $name\.layers\$" "$2" | sha256sum -c --quiet - >&2) || return 1
  # Nothing of the list is used before every line has exactly the expected form.
  [ "$(head -1 "$DL/$name.layers")" = "fubs-meet-layers 1 $1" ] || return 1
  tail -n +2 "$DL/$name.layers" > "$list"; [ -s "$list" ] || return 1
  if grep -qvE '^[0-9a-f]{64} [1-9][0-9]{0,8} [0-9]{3} ([0-9a-f]{64} [1-9][0-9]{0,11}|- 0)$' "$list"; then return 1; fi
  awk '$3 != sprintf("%03d", NR - 1) { exit 1 }' "$list" || return 1
  # Leave what an interrupted download of the same files has brought already.
  find "$DL" -mindepth 1 -maxdepth 1 ! -name list ! -name 'SHA256SUMS*' -printf '%f\n' | while IFS= read -r n; do grep -q "^${n%.part} " "$list" || rm -rf "${DL:?}/$n"; done
  all=$(awk '{ s += $2 } END { printf "%.0f", s }' "$list")
  own=1; [ "$(free_bytes)" -gt $((2 * $(awk '!($4 in x) { x[$4]; s += $5 } END { printf "%.0f", s }' "$list"))) ] || own="" # room for the copies
  for own in $own ""; do
    rm -rf "$DL/own"; [ -z "$own" ] || { awk '$4 != "-" { print $4 }' "$list" | sort -u > "$DL/ids"; own_layers "$DL/ids"; }
    left=0
    while read -r sha bytes no id raw; do
      [ -f "$DL/own/$id" ] && continue
      [ -f "$DL/$sha" ] || left=$((left + bytes))
    done < "$list"
    [ "$(free_bytes)" -gt "$left" ] || die "not enough free space in $DIR: $(mb "$left") needed"
    printf 'Version %s: %s to download (the whole version: %s)\n' "$1" "$(mb "$left")" "$(mb "$all")" >&2
    got=0
    while read -r sha bytes no id raw; do
      if [ -f "$DL/own/$id" ] || [ -f "$DL/$sha" ]; then continue; fi
      PH=load NEED=$left HAVE=$got; st running "Downloading: $(mb $got) of $(mb "$left")"
      # Every second the panel sees how much is there; the counting ends with the download.
      local bar=""; if [ -n "${FUBS_STATUS:-}" ]; then (while sleep 1; do HAVE=$((got + $(stat -c %s "$DL/$sha.part" 2>/dev/null || echo 0))); st running "Downloading: $(mb $HAVE) of $(mb "$left")"; done) >/dev/null 2>&1 8>&- 9>&- & bar=$!; BAR=$bar; fi
      get_part "$(url "$name.tar.gz.part$no" "$3")" "$sha" "$bytes"
      [ -z "$bar" ] || { kill "$bar" 2>/dev/null; wait "$bar" 2>/dev/null || true; BAR=""; rm -f "$DIR"/.app.??????; }
      got=$((got + bytes))
    done < "$list"
    PH=unpack HAVE=$left; st running "Installing the files"
    # Files of an earlier, interrupted download are checked too.
    while read -r sha bytes no id raw; do
      [ -f "$DL/own/$id" ] || [ "$(sum_of "$DL/$sha")" = "$sha" ] || { rm -f "$DL/$sha"; die "checksum mismatch for part $no: start it again"; }
    done < "$list"
    if join_image "$list" | docker load >/dev/null && docker image inspect "fubs-meet:$1" >/dev/null 2>&1; then return 0; fi
    [ -d "$DL/own" ] || die "Docker could not load the image"
    printf 'Could not use the parts on this server; downloading everything\n' >&2
  done
}
fetch() { # [version] -> prints version; leaves the image loaded
  mkdir -p "$DL"; chmod 700 "$DL" # not in /tmp, which can be small or in memory
  exec 8>"$DIR/.download.lock"; flock -n 8 || die "another download is running"
  local asked="${1:-}"; PH=look; st running "Looking for the newest release"
  # The panel names the version. When it is the newest one it is in the main folder; only older ones are looked for: release/older says in which state of the repository each of them is.
  if [ -n "${1:-}" ] && [ -z "$MIRROR" ] && get "$(url VERSION)" "$DL/VERSION" --max-filesize 100 && [ "$(tr -d '[:space:]' < "$DL/VERSION")" = "$1" ]; then set --; fi
  # Versions before 4.9 have no signature of their own: the signed list of the newest release holds the sum of "older", and that the sum of their lists.
  local want=""; REF=""
  if [ -n "${1:-}" ] && [ -z "$MIRROR" ] && get "$(url older)" "$DL/older" --max-filesize 100000; then
    if get "$(url SHA256SUMS)" "$DL/newest" && get "$(url SHA256SUMS.sig)" "$DL/newest.sig" --max-filesize 10000 && genuine "$DL/newest" "$DL/newest.sig" && grep -q "^$(sum_of "$DL/older")  older\$" "$DL/newest"; then
      want=$(awk -v v="$1" '$1 == v && $3 ~ /^[0-9a-f]+$/ && length($3) == 64 {print $3; exit}' "$DL/older")
    fi
    REF=$(awk -v v="$1" '$1 == v && $2 ~ /^[0-9a-f]+$/ && length($2) == 40 {print $2; exit}' "$DL/older")
  fi
  get "$(url SHA256SUMS "${1:-}")" "$DL/SHA256SUMS" || die "cannot download the release list: $WHY. Nothing was changed. Try again later, or update from a file (sudo fubs-meet update --image)"
  if [ -z "$want" ] || [ "$(sum_of "$DL/SHA256SUMS")" != "$want" ]; then
    get "$(url SHA256SUMS.sig "${1:-}")" "$DL/SHA256SUMS.sig" --max-filesize 10000 || rm -f "$DL/SHA256SUMS.sig"
    must_be_genuine "$DL/SHA256SUMS" "$DL/SHA256SUMS.sig" "This release"
  fi
  local file; file=$(awk '{print $2}' "$DL/SHA256SUMS" | grep '^fubs-meet-.*-amd64\.tar\.gz$' | head -1)
  [ -n "$file" ] || die "no image in the release"
  local ver=${file#fubs-meet-}; ver=${ver%-amd64.tar.gz}
  [[ $ver =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "the release list is damaged"
  # A signed list of another day is no answer either: the version asked for, and never an older one that was not asked for.
  [ -z "$asked" ] || [ "$ver" = "$asked" ] || die "the release found is $ver, not $asked. Nothing was changed"
  local now; now=$(current); if [ -z "$asked" ] && [ "${FORCE:-}" != 1 ] && [ -n "$now" ] && [ "$ver" != "$now" ] && [ "$(printf '%s\n%s\n' "$ver" "$now" | sort -V | tail -1)" = "$now" ]; then rm -rf "$DL"; echo "$now"; return; fi
  if [ "$ver" = "$(current)" ] && [ "${FORCE:-}" != 1 ]; then rm -rf "$DL"; echo "$ver"; return; fi
  # Downloaded ahead and checked then: exactly these files, and the image is still the one that was loaded.
  if [ "$(cat "$HOST/ready" 2>/dev/null)" = "$(ready_mark "$ver")" ]; then rm -rf "$DL"; echo "$ver"; return; fi
  if ! fetch_layers "$ver" "$DL/SHA256SUMS" "${1:-}"; then # releases before 3.11, or a list that cannot be used
    printf 'Downloading %s …\n' "$file" >&2; st running "Downloading the whole version"
    download "$file" "${1:-}" "$DL/$file" || die "download failed (GitHub blocked? use FUBS_MIRROR or --image)"
    load_image "$DL/$file" "$DL/SHA256SUMS" >/dev/null || { rm -f "$DL/$file"; die "the image was refused"; }
  fi
  if [ -n "${KEEP_SUMS:-}" ]; then find "$DL" -mindepth 1 ! -name SHA256SUMS -delete; else rm -rf "$DL"; fi
  echo "$ver"
}
ready_mark() { echo "$1 $(sum_of "$DL/SHA256SUMS") $(docker image inspect -f '{{.Id}}' "fubs-meet:$1" 2>/dev/null || echo none)"; }
ready() { # [version]: download, check and keep; the running server is not touched
  local v; from=$(current); OP=ready; PH=look; ver="${1:-}"; snap=""
  mkdir -p "$DL"; ver=$(KEEP_SUMS=1 fetch "${1:-}"); [ -n "$ver" ] || die "could not read the image version"
  if [ "$ver" != "$from" ]; then
    [ ! -f "$DL/SHA256SUMS" ] || { mkdir -p "$HOST"; ready_mark "$ver" > "$HOST/ready"; }
    # An earlier one that was kept ready and never installed.
    for v in $(docker images --format '{{.Tag}}' fubs-meet | grep -E '^[0-9]+\.[0-9]+\.[0-9]+$'); do
      [ "$v" = "$ver" ] || [ "$v" = "$from" ] || [ "$(printf '%s\n%s\n' "$v" "$from" | sort -V | tail -1)" = "$from" ] || docker rmi "fubs-meet:$v" >/dev/null 2>&1 || true
    done
  fi
  rm -rf "$DL"; facts; say "version $ver is ready"; st done "Version $ver is downloaded, checked and ready to install"
}
snapshot() { # full copy of what the server keeps, without recordings: database (accounts, password hashes, meetings),
  # settings (domain, public IP, ports, WAF), certificates, keys, branding, notification setup. Keeps 10.
  mkdir -p "$DIR/snapshots"; chmod 700 "$DIR/snapshots"
  [ -d "$DIR/data" ] || return 0
  # A running server writes to its database all the time: the copy takes a consistent one, not the live files.
  local db tmp ex=() base; db=$(docker exec $NAME node /opt/fubs/runtime/ctl.mjs backup 2>/dev/null) || db=""
  base=$DIR/data/backups/$(basename "$db" 2>/dev/null)
  tmp=$(mktemp -d "$DIR/snapshots/.copy.XXXXXX") || return 1; mkdir -m 700 "$tmp/data"
  if [ -n "$db" ] && [ -s "$base" ]; then ex=(--exclude=data/meet.db --exclude=data/meet.db-wal --exclude=data/meet.db-shm); cp "$base" "$tmp/data/meet.db"; fi
  local f="$DIR/snapshots/fubs-meet-$(date +%Y-%m-%dT%H-%M-%S)-${1:-manual}.tar.gz"
  local conf=(); [ -f "$DIR/fubs-meet.conf" ] && conf=(fubs-meet.conf)
  tar -C "$DIR" --exclude=data/logs --exclude=data/backups --exclude=data/run --exclude=data/update --exclude=data/recordings --exclude=data/models "${ex[@]}" \
    -cf "$tmp/all.tar" data "${conf[@]}" 2>/dev/null || [ $? = 1 ] || { rm -rf "$tmp"; return 1; } # 1: a file changed while it was read
  if [ ${#ex[@]} != 0 ]; then tar -C "$tmp" -rf "$tmp/all.tar" data/meet.db || { rm -rf "$tmp"; return 1; }; fi
  gzip -c "$tmp/all.tar" > "$f" || { rm -rf "$tmp"; rm -f "$f"; return 1; }
  rm -rf "$tmp"
  chmod 600 "$f"
  ls -1t "$DIR"/snapshots/fubs-meet-*.tar.gz 2>/dev/null | tail -n +11 | xargs -r rm -f
  facts >/dev/null 2>&1 || true
  echo "$f"
}
backup() {
  if docker exec $NAME node /opt/fubs/runtime/ctl.mjs backup 2>/dev/null; then return; fi
  # Server stopped: copy the database file.
  mkdir -p "$DIR/data/backups"; local f="$DIR/data/backups/meet-$(date +%Y-%m-%dT%H-%M-%S)-offline.db"
  [ -f "$DIR/data/meet.db" ] && cp "$DIR/data/meet.db" "$f" && chmod 600 "$f" && echo "$f"
}
# ---- a second disk for recordings (docs/ARCHITECTURE.md, Second disk from the panel) ----
# Four operations and no others: list the disks, prepare one empty disk, write recordings to the default folder again, and
# let the server use the rest of its own disk.
# A disk is offered, and formatted, only when every check of disk_state passes. Whatever cannot be found out counts as "no".
# The variables FUBS_* here are for tests. They come from root's environment only, never from a request.
FSTAB=${FUBS_FSTAB:-/etc/fstab}
MNT=${FUBS_MNT:-/mnt/fubs-recordings}
DISK_MIN=${FUBS_DISK_MIN:-10000000000}
WHY="" WHY_TEXT="" JOB_ID="" JOB_OP="" JOB_DISK=""
now_ms() { date +%s%3N; }
clean() { LC_ALL=C tr -cd 'A-Za-z0-9 ._:/@()+-' | sed 's/^ *//; s/  */ /g; s/ *$//' | cut -c1-"${1:-80}"; } # safe inside JSON
sys() { cat "/sys/block/$1/$2" 2>/dev/null | clean || true; }
why_text() {
  case "$1" in
    system) echo "the system, Docker or this program runs from this disk" ;; parts) echo "it has partitions" ;;
    sign) echo "it has a file system, or is part of a RAID, LVM or encrypted volume" ;; data) echo "it is not empty: there is data on it" ;;
    mounted) echo "it is mounted" ;; swap) echo "it is used as swap" ;; used) echo "another program or volume uses it" ;;
    fstab) echo "$FSTAB names it" ;; small) echo "it is too small" ;; removable) echo "it is removable or connected by USB" ;;
    readonly) echo "it is read-only" ;; twin) echo "two disks report the same identity" ;; noid) echo "it has no identity that can be checked" ;;
    unread) echo "it could not be read" ;; request) echo "the request was not valid" ;; expired) echo "the request is too old" ;;
    changed) echo "this is no longer the disk that was chosen" ;; busy) echo "an update or another disk operation is running" ;;
    table) echo "$FSTAB could not be changed; nothing was formatted" ;; tools) echo "a program for this is missing (mkfs.ext4, wipefs, blkid, cmp)" ;;
    format) echo "formatting failed" ;; mount) echo "the disk was formatted but could not be mounted; $FSTAB is as before" ;;
    grow) echo "the space could not be added completely; nothing was lost. Try once more" ;; full) echo "there is no free space on this disk" ;;
    start) echo "the server did not start with the new folder, so the previous one is used again" ;; *) echo "not everything about it could be checked" ;;
  esac
}
no() { WHY=$1; WHY_TEXT=$(why_text "$1"); return 1; }
disk_names() { # whole disks only; never loop, RAID, LVM or compressed memory devices
  local d n
  if [ -n "${FUBS_TEST_DISKS:-}" ]; then printf '%s\n' $FUBS_TEST_DISKS; return; fi
  for d in /sys/block/*; do n=${d##*/}; [[ $n =~ ^(sd[a-z]+|vd[a-z]+|xvd[a-z]+|nvme[0-9]+n[0-9]+)$ ]] && [ "$(sys "$n" size)" != 0 ] && echo "$n"; done; true
}
disk_bytes() { local s; s=$(sys "$1" size); [[ $s =~ ^[0-9]+$ ]] && echo $((s * 512)) || echo 0; }
disk_serial() { local f v; for f in wwid device/wwid serial device/serial; do v=$(sys "$1" $f); [ -z "$v" ] || { echo "$v"; return; }; done; lsblk -dnro SERIAL "/dev/$1" 2>/dev/null | clean || true; }
disk_id() { # the same only for the same disk on the same connection since it was attached; the name alone is never enough
  local ser seq path; ser=$(disk_serial "$1"); seq=$(sys "$1" diskseq); path=$(readlink -f "/sys/block/$1") || return 1
  [ -n "$ser$seq" ] || return 1
  printf '%s\n' "$ser" "$seq" "$(disk_bytes "$1")" "$path" "$(cat /proc/sys/kernel/random/boot_id)" | sha256sum | cut -d' ' -f1
}
base_disks() { # kernel name of a volume: the whole disks under it
  local n=$1 s found=""
  [ -e "/sys/class/block/$n" ] || return 1
  [ ! -e "/sys/class/block/$n/partition" ] || n=$(basename "$(readlink -f "/sys/class/block/$n/..")")
  for s in "/sys/class/block/$n/slaves"/*; do [ -e "$s" ] || continue; found=1; base_disks "${s##*/}" || return 1; done
  [ -n "$found" ] || echo "$n"
}
system_disks() { # fails when the disk of one of these folders cannot be found out
  local p mm src dev
  for p in / /boot /boot/efi /usr /var "$(docker info -f '{{.DockerRootDir}}' 2>/dev/null || true)" /var/lib/docker "$DIR" ${FUBS_TEST_SYSTEM:-}; do
    [ -n "$p" ] && [ -d "$p" ] || continue
    read -r mm src < <(findmnt -nvro MAJ:MIN,SOURCE -T "$p" | tail -1) || return 1
    if [ -e "/sys/dev/block/$mm" ]; then dev=$(basename "$(readlink -f "/sys/dev/block/$mm")")
    elif [ -b "$src" ]; then dev=$(basename "$(readlink -f "$src")")
    else return 1; fi
    base_disks "$dev" || return 1
  done
}
zeros() { cmp -s -n "$3" -i "$2:0" "$1" /dev/zero; } # device, start, bytes; an unreadable place is not zero
blank() { # device, bytes: both ends (16 MB) and 512 places of 1 MB in between; a small disk completely
  local m=1048576 i
  [ "$2" -gt $((1024 * m)) ] || { zeros "$1" 0 "$2"; return; }
  zeros "$1" 0 $((16 * m)) && zeros "$1" $(($2 - 16 * m)) $((16 * m)) || return 1
  for ((i = 1; i < 513; i++)); do zeros "$1" $(($2 / 513 * i / 4096 * 4096)) $m || return 1; done
}
opened() { local x; x=$(find /proc/[0-9]*/fd -lname "/dev/$1" 2>/dev/null || true); [ -n "$x" ]; }
disk_state() { # name [quick]: prints "ok", or why this disk is not touched. quick: without reading the places in between
  local n=$1 dev=/dev/$1 b sd ser mm x rc
  [ -b "$dev" ] && [ -d "/sys/block/$n" ] || { echo unread; return; }
  sd=$(system_disks) || { echo unsure; return; }
  ! grep -qxF "$n" <<<"$sd" || { echo system; return; }
  mm=$(sys "$n" dev); b=$(disk_bytes "$n")
  [ -n "$mm" ] && [ "$b" -gt 0 ] && [ "$(blockdev --getsize64 "$dev" 2>/dev/null)" = "$b" ] || { echo unread; return; }
  for x in "/sys/block/$n/$n"*; do [ ! -e "$x/partition" ] || { echo parts; return; }; done
  # The answers are collected first: in a pipe the end of another process would look like "not found".
  x=$(cat /proc/[0-9]*/mountinfo 2>/dev/null | awk -v m="$mm" '$3 == m' || true); [ -z "$x" ] || { echo mounted; return; }
  x=$(awk -v d="$dev" '$1 == d' /proc/swaps) || { echo unsure; return; }; [ -z "$x" ] || { echo swap; return; }
  for x in "/sys/block/$n/holders"/* "/sys/block/$n/slaves"/*; do [ ! -e "$x" ] || { echo used; return; }; done
  [ "$(sys "$n" ro)" = 0 ] || { echo readonly; return; }
  [ "$(sys "$n" removable)" = 0 ] && [[ $(readlink -f "/sys/block/$n") != */usb[0-9]* ]] || { echo removable; return; }
  while read -r x _ || [ -n "$x" ]; do [[ $x != /dev/* ]] || [ "$(readlink -f "$x")" != "$dev" ] || { echo fstab; return; }; done < "$FSTAB"
  [ "$b" -ge "$DISK_MIN" ] || { echo small; return; }
  disk_id "$n" >/dev/null || { echo noid; return; }
  ser=$(disk_serial "$n")
  if [ -n "$ser" ]; then for x in /sys/block/*; do x=${x##*/}; [ "$x" = "$n" ] || [ "$(disk_bytes "$x")" != "$b" ] || [ "$(disk_serial "$x")" != "$ser" ] || { echo twin; return; }; done; fi
  # The system itself opens a new disk for a moment; a program that keeps it open uses it.
  if opened "$n"; then sleep 1; if opened "$n"; then sleep 2; ! opened "$n" || { echo used; return; }; fi; fi
  x=$(wipefs "$dev" 2>/dev/null) || { echo unread; return; }
  [ -z "$x" ] || { echo sign; return; }
  rc=0; blkid -p "$dev" >/dev/null 2>&1 || rc=$?; [ $rc = 2 ] || { echo sign; return; } # 2: nothing known was found
  if [ "${2:-}" = quick ]; then zeros "$dev" 0 1048576 && zeros "$dev" $((b - 1048576)) 1048576 || { echo data; return; }
  else blank "$dev" "$b" || { echo data; return; }; fi
  echo ok
}
put() { local t; t=$(mktemp "$HOST/.tmp.XXXXXX"); cat > "$t"; chmod 644 "$t"; mv "$t" "$HOST/$1"; }
job() { # state [reason or step]: what the panel shows; the log here stays out of the app's reach
  mkdir -p "$HOST"; [ "$1" != refused ] || [ -z "$JOB_ID" ] || sleep "${FUBS_DISK_PAUSE:-1}"
  printf '{"id":"%s","op":"%s","disk":"%s","state":"%s","why":"%s","at":%s}\n' "$JOB_ID" "$JOB_OP" "$JOB_DISK" "$1" "${2:-}" "$(now_ms)" | put job.json
  [ -z "$JOB_OP" ] || [ "$JOB_OP" = list ] || printf '%s %s %s %s %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "${JOB_OP:--}" "${JOB_DISK:--}" "$1" "${2:-}" >> "$HOST/disk.log"
}
disks_list() { # for the panel
  local n st sep="" t fs size free mm seen=" " home
  home=$(findmnt -nro MAJ:MIN -T / | tail -1)
  { printf '{"id":"%s","at":%s,"recordings":"%s","disks":[' "$JOB_ID" "$(now_ms)" "$(cat "$DIR/recordings.path" 2>/dev/null | clean 200 || true)"
    for n in $(disk_names); do
      st=$(disk_state "$n") || st=unsure; [ -n "$st" ] || st=unsure
      printf '%s{"name":"%s","size":%s,"model":"%s","serial":"%s","ssd":%s,"id":"%s","why":"%s"}' "$sep" "$n" "$(disk_bytes "$n")" "$(sys "$n" device/model)" "$(disk_serial "$n")" \
        "$([ "$(sys "$n" queue/rotational)" = 0 ] && echo true || echo false)" "$(disk_id "$n" || true)" "$([ "$st" = ok ] || echo "$st")"
      sep=,
    done
    printf ']'; if grow_plan; then printf ',"own":{"size":%s,"free":%s}' "$GROW_SIZE" "$GROW_FREE"; fi
    printf ',"mounts":['; sep=""
    while read -r t fs size free mm; do # file systems in use elsewhere, only as information
      [[ $size =~ ^[0-9]+$ && $free =~ ^[0-9]+$ ]] && [ "$mm" != "$home" ] && [[ $seen != *" $mm "* ]] && [[ $t != /boot* ]] && [ "$t" = "$(printf %s "$t" | clean 200)" ] || continue
      seen+="$mm "; printf '%s{"path":"%s","fs":"%s","size":%s,"free":%s}' "$sep" "$t" "$fs" "$size" "$free"; sep=,
    done < <(timeout 10 findmnt -rnb -t ext3,ext4,xfs,btrfs,zfs,nfs,nfs4,cifs -o TARGET,FSTYPE,SIZE,AVAIL,MAJ:MIN 2>/dev/null)
    printf ']}\n'; } | put disks.json
}
record_to() { # folder or "default": where new recordings go; the previous place comes back if the server does not start
  local v d old=""; v=$(docker inspect -f '{{.Config.Image}}' $NAME 2>/dev/null | sed 's/.*://'); [ -n "$v" ] || { WHY=start; WHY_TEXT="the server is not installed"; return 1; }
  [ ! -s "$DIR/recordings.path" ] || old=$(cat "$DIR/recordings.path")
  if [ "$1" = default ]; then rm -f "$DIR/recordings.path"
  else d="${1%/}/fubs-meet-recordings"; mkdir -p "$d" && chmod 700 "$d" && touch "$d/.fubs-recordings" && echo "$d" > "$DIR/recordings.path" || { no start; return 1; }; fi
  if (run "$v") && up; then return 0; fi
  if [ -n "$old" ]; then echo "$old" > "$DIR/recordings.path"; else rm -f "$DIR/recordings.path"; fi
  (run "$v") && up || true
  no start
}
prepare() { # name id bytes. Fails with WHY. Everything about the disk is found out here, again, right before it is formatted.
  local n=$1 dev=/dev/$1 st m uuid i new
  for i in mkfs.ext4 wipefs blkid cmp lsblk findmnt; do command -v $i >/dev/null || { no tools; return 1; }; done
  disk_names | grep -xF -- "$n" >/dev/null || { no changed; return 1; }
  [ "$(disk_bytes "$n")" = "$3" ] && [ "$(disk_id "$n" || true)" = "$2" ] || { no changed; return 1; }
  st=$(disk_state "$n") || st=unsure; [ "$st" = ok ] || { no "${st:-unsure}"; return 1; }
  # The place, before anything is written: a folder that is empty, not mounted and not in the table yet.
  [ -f "$FSTAB" ] && [ ! -L "$FSTAB" ] || { no table; return 1; }
  m=""; for i in "" -2 -3 -4 -5 -6 -7 -8 -9; do
    [ ! -L "$MNT$i" ] && ! mountpoint -q "$MNT$i" && ! awk -v m="$MNT$i" '$2 == m { f = 1 } END { exit !f }' "$FSTAB" && [ -z "$(ls -A "$MNT$i" 2>/dev/null)" ] && { m=$MNT$i; break; }
  done
  [ -n "$m" ] && mkdir -p "$m" || { no table; return 1; }
  uuid=$(cat /proc/sys/kernel/random/uuid); new="$FSTAB.fubs-new"; rm -f "$new"
  # nofail: the server also starts without this disk. before=docker: the disk is there when the container starts.
  { cp -p "$FSTAB" "$new" && { [ -z "$(tail -c1 "$new")" ] || echo >> "$new"; } &&
    echo "UUID=$uuid $m ext4 defaults,nofail,nodev,nosuid,noexec,x-systemd.device-timeout=30s,x-systemd.before=docker.service 0 2" >> "$new"; } || { rm -f "$new"; no table; return 1; }
  job running format
  [ "$(disk_id "$n" || true)" = "$2" ] || { rm -f "$new"; no changed; return 1; }
  st=$(disk_state "$n" quick) || st=unsure; [ "$st" = ok ] || { rm -f "$new"; no "${st:-unsure}"; return 1; }
  # One -F: whole disk without a question. mkfs still refuses a disk that is in use.
  mkfs.ext4 -q -F -m 0 -L fubs-rec -U "$uuid" "$dev" </dev/null >/dev/null 2>&1 || { rm -f "$new"; no format; return 1; }
  cp -p "$FSTAB" "$FSTAB.fubs-old" && mv "$new" "$FSTAB" || { rm -f "$new"; no mount; return 1; }
  if [ -d /run/systemd/system ]; then systemctl daemon-reload >/dev/null 2>&1 || true; fi
  if ! mountpoint -q "$m" && ! mount -T "$FSTAB" "$m" >/dev/null 2>&1 || [ "$(findmnt -nro MAJ:MIN -M "$m" | tail -1)" != "$(sys "$n" dev)" ]; then
    cp -p "$FSTAB.fubs-old" "$new" && mv "$new" "$FSTAB"; no mount; return 1
  fi
  PLACE=$m
}
# ---- the rest of the server's own disk ----
# An enlarged virtual disk, or an installation that took only a part of it: Linux does not use the rest by itself. This only makes
# larger, while everything runs: nothing is moved, formatted or made smaller. What is not a plain partition or a plain LVM volume with
# ext4 or XFS is left alone. The same is shown by runtime/diskspace.mjs without this tool.
GROW_MIN=${FUBS_GROW_MIN:-5000000000}
GROW=() GROW_FREE=0 GROW_VOL="" GROW_FS="" GROW_AT="" GROW_SIZE=0
grow_plan() {
  local mm top p q d s z e end="" last free lvm="" v total block=/sys/class/block some=$((GROW_MIN / 5)); GROW=(); GROW_FREE=0; GROW_SIZE=0; free=0
  read -r mm GROW_FS GROW_SIZE GROW_AT < <(findmnt -nbro MAJ:MIN,FSTYPE,SIZE,TARGET -T "$DIR" | tail -1) || return 1
  [[ $GROW_SIZE =~ ^[0-9]+$ && $GROW_FS =~ ^(ext3|ext4|xfs)$ && $GROW_AT =~ ^/[A-Za-z0-9._/-]*$ && -e /sys/dev/block/$mm ]] || return 1
  top=$(basename "$(readlink -f "/sys/dev/block/$mm")"); GROW_VOL=/dev/$top; local members=$top
  if [ -d "$block/$top/dm" ]; then
    [[ $(cat "$block/$top/dm/uuid") == LVM-* ]] || return 1; lvm=1; GROW_VOL=/dev/mapper/$(cat "$block/$top/dm/name")
    for p in lvs pvs pvresize lvextend; do command -v $p >/dev/null || return 1; done
    v=$(lvs --noheadings -o segtype "$GROW_VOL" 2>/dev/null | tr -d ' ' | sort -u) || return 1; [ "$v" = linear ] || return 1
    members=$(ls "$block/$top/slaves"); [ -n "$members" ] || return 1
  fi
  for p in $members; do
    [ ! -d "$block/$p/dm" ] && [ -b "/dev/$p" ] || return 1; q=0
    if [ -e "$block/$p/partition" ]; then
      d=$(readlink -f "$block/$p"); d=${d%/*}; end=0; last=0; disk_names | grep -xF -- "${d##*/}" >/dev/null || return 1
      for s in "$d"/*/partition; do
        s=${s%/partition}; z=$(cat "$s/size"); e=$(($(cat "$s/start") + z)); [ "$z" -gt 2 ] || return 1 # 2: an extended partition
        [ "$e" -le "$end" ] || end=$e; [ "$(cat "$s/start")" -le "$last" ] || last=$(cat "$s/start")
      done
      q=$((($(cat "$d/size") - end) * 512))
      if [ "$last" = "$(cat "$block/$p/start")" ] && [ "$q" -gt "$some" ]; then GROW+=("part ${d##*/} $(cat "$block/$p/partition") $p"); free=$((free + q)); else q=0; fi
    fi
    if [ -n "$lvm" ]; then
      read -r v e < <(pvs --noheadings --nosuffix --units b -o dev_size,pv_size "/dev/$p" 2>/dev/null) || return 1
      [ $((v - e)) -le "$some" ] || { free=$((free + v - e)); q=1; }
      [ "$q" = 0 ] || GROW+=("pv $p")
    fi
  done
  if [ -n "$lvm" ]; then v=$(lvs --noheadings --nosuffix --units b -o vg_free "$GROW_VOL" 2>/dev/null | tr -d ' ') || return 1; free=$((free + v)); [ "$free" -le "$some" ] || GROW+=(lv); fi
  total=$(($(cat "$block/$top/size") * 512)); v=$((total - GROW_SIZE)); if [ $v -gt "$GROW_MIN" ] && [ $v -gt $((total / 10)) ]; then free=$((free + v)); fi
  if [ "$free" -lt "$GROW_MIN" ]; then GROW=(); return 0; fi
  GROW+=(fs); GROW_FREE=$free
}
part_grow() { # disk number partition: the end moves to the end of the disk; the table is put back when that fails
  local was old=$HOST/table.$1; was=$(cat "/sys/class/block/$3/size")
  if command -v growpart >/dev/null; then growpart "/dev/$1" "$2" >/dev/null 2>&1 || return 1
  else
    command -v sfdisk >/dev/null && command -v partx >/dev/null || return 1
    (umask 077; sfdisk -d "/dev/$1" > "$old" 2>/dev/null) || return 1
    ! grep -q '^label: gpt' "$old" || sfdisk -q --no-reread --force --relocate gpt-bak-std "/dev/$1" >/dev/null 2>&1 || return 1
    echo ', +' | sfdisk -q --no-reread --force -N "$2" "/dev/$1" >/dev/null 2>&1 || { sfdisk -q --no-reread --force "/dev/$1" < "$old" >/dev/null 2>&1; return 1; }
    partx -u --nr "$2" "/dev/$1" >/dev/null 2>&1 || true
  fi
  [ "$(cat "/sys/class/block/$3/size")" -gt "$was" ]
}
grow() { # Fails with WHY. What can be grown is found out here, again.
  local x had
  grow_plan || { no unsure; return 1; }; [ "$GROW_FREE" -gt 0 ] || { no full; return 1; }
  case $GROW_FS in xfs) x=xfs_growfs ;; *) x=resize2fs ;; esac; command -v $x >/dev/null || { no tools; return 1; }
  had=$GROW_SIZE; job running grow
  for x in "${GROW[@]}"; do
    set -- $x
    case $1 in
      part) part_grow "$2" "$3" "$4" || { no grow; return 1; } ;;
      pv) pvresize "/dev/$2" >/dev/null 2>&1 || { no grow; return 1; } ;;
      lv) lvextend -l +100%FREE "$GROW_VOL" >/dev/null 2>&1 || { no grow; return 1; } ;;
      fs) if [ "$GROW_FS" = xfs ]; then xfs_growfs "$GROW_AT"; else resize2fs "$GROW_VOL"; fi >/dev/null 2>&1 || { no grow; return 1; } ;;
    esac
  done
  [ "$(findmnt -nbro SIZE -T "$DIR" | tail -1)" -gt "$had" ] || { no grow; return 1; }
}
grow_by_hand() {
  grow_plan || die "this disk is set up in a way that is not changed here"
  [ "$GROW_FREE" -gt 0 ] || { say "the whole disk is in use already"; return 0; }
  echo "$((GROW_FREE / 1000000000)) GB are added to the disk of the server. Nothing is deleted; it cannot be taken back. Make a snapshot of a virtual machine first."
  local got; read -r -p "Go on? (yes/no) " got; [ "$got" = yes ] || die "nothing was changed"
  disk_lock || die "$(why_text busy)"
  JOB_ID=""; JOB_OP=grow; JOB_DISK=""; grow || { job failed "$WHY"; die "$WHY_TEXT"; }; job done; say "the server uses its whole disk now ($(df -h --output=size "$DIR" | tail -1 | tr -d ' '))"
}
disk_lock() { exec 9>"${FUBS_RUN:-/run}/fubs-meet-update.lock"; flock -n 9; } # shared with updates: both replace the container
# ---- The command line in the panel (Maintenance → Command line) ----
# Put in place by every installation and update; "fubs-meet terminal off" takes it away and later updates keep to that. systemd
# listens on a socket in the folder of the host, which only root (and so the app in its container) can open, and starts
# "fubs-meet _shell" for every connection: a shell of root. The door before it is in the app: only owners, from the allowed
# addresses, with their password again and the two-step code.
shell_can() { for c in script bash pkill stty mkfifo; do command -v $c >/dev/null || { echo "$c"; return 1; }; done; [ -d /run/systemd/system ] || { echo systemd; return 1; }; }
shell_on() {
  local miss; miss=$(shell_can) || die "this needs $miss on the server"
  mkdir -p "$HOST/shell"; chmod 700 "$HOST/shell"
  cat > /etc/systemd/system/fubs-meet-shell.socket <<UNIT
[Unit]
Description=FUBS Meet: command line in the web panel
[Socket]
ListenStream=$HOST/shell/sock
SocketMode=0600
DirectoryMode=0700
Accept=yes
MaxConnections=4
RemoveOnStop=yes
[Install]
WantedBy=sockets.target
UNIT
  cat > /etc/systemd/system/fubs-meet-shell@.service <<'UNIT'
[Unit]
Description=FUBS Meet: shell for the web panel
CollectMode=inactive-or-failed
[Service]
ExecStart=/usr/local/bin/fubs-meet _shell
StandardInput=socket
StandardOutput=socket
StandardError=null
UNIT
  systemctl daemon-reload; systemctl enable --now fubs-meet-shell.socket >/dev/null 2>&1 || die "could not start it (systemctl status fubs-meet-shell.socket)"
  rm -f "$HOST/shell-off"
}
shell_off() {
  systemctl disable --now fubs-meet-shell.socket >/dev/null 2>&1 || true
  local f t; for f in /run/fubs-meet-shell/*; do [ -f "$f" ] && t=$(cat "$f") && shell_end "$t"; done
  rm -rf "$HOST/shell" /run/fubs-meet-shell /etc/systemd/system/fubs-meet-shell.socket /etc/systemd/system/fubs-meet-shell@.service; systemctl daemon-reload >/dev/null 2>&1 || true
}
shell_end() { # everything that still runs on this terminal; the session of Linux is not part of our service
  [[ $1 =~ ^/dev/pts/[0-9]{1,6}$ ]] || return 0
  pkill -HUP -t "${1#/dev/}" 2>/dev/null || true; sleep 0.5; pkill -KILL -t "${1#/dev/}" 2>/dev/null || true
}
shell_serve() {
  local op id c r more dir=${FUBS_SHELL_RUN:-/run/fubs-meet-shell} f w; export LC_ALL=C
  IFS=' ' read -r -t 5 -n 100 op id c r more || return 0
  [[ $op =~ ^(open|size)$ && $id =~ ^[0-9a-f]{32}$ && $c =~ ^[1-9][0-9]{1,2}$ && $r =~ ^[1-9][0-9]{0,2}$ && -z $more ]] || return 0
  mkdir -p "$dir"; chmod 700 "$dir"; f=$dir/$id
  if [ "$op" = size ]; then [ -f "$f" ] && stty -F "$(cat "$f")" cols "$c" rows "$r" 2>/dev/null; return 0; fi
  [ ! -e "$f" ] || return 0
  w=$(mktemp -d "$dir/in.XXXXXX"); mkfifo -m 600 "$w/keys"; exec 3<&0
  # The keys go through a pipe, so that the end of the connection is noticed and ends what still runs on the terminal.
  # Opened for reading and writing: opening must not wait for the other side.
  exec 4<>"$w/keys"
  ( cat <&3 >&4; [ -f "$f" ] && shell_end "$(cat "$f")" ) & local keys=$!
  env -i PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin TERM=xterm-256color LANG=C.UTF-8 SHELL=/bin/bash HOME=/root USER=root LOGNAME=root FUBS_PANEL_SHELL=1 F="$f" C="$c" R="$r" \
    PROMPT_COMMAND='history -a' HISTCONTROL=ignoreboth HISTSIZE=5000 HISTFILESIZE=5000 `# every command is kept at once, as Linux does it at the end; one that begins with a space is not` \
    script -qfc 'tty > "$F"; stty sane echo cols "$C" rows "$R"; unset F C R; cd "$HOME" 2>/dev/null || cd /; exec bash -l' /dev/null <&4 2>/dev/null 3<&- 4<&- || true
  [ -f "$f" ] && shell_end "$(cat "$f")"; kill "$keys" 2>/dev/null || true; pkill -P "$keys" 2>/dev/null || true; rm -rf "$f" "$w"
}

disk_panel() {
  local req t arg last
  export LC_ALL=C; mkdir -p "$HOST"; touch "$HOST/seen"; chmod 600 "$HOST/seen"
  # The app can write this file, so it may be anything: never follow a link, never wait, read little, accept one exact form.
  req=$(timeout 5 dd if="$DIR/data/update/disk" iflag=nofollow,nonblock bs=400 count=1 status=none 2>/dev/null | tr '\0' '?') || return 0
  if ! [[ $req =~ ^fubs-disk\ 1\ ([0-9a-f]{32})\ ([0-9]{13})\ (list|default|grow|prepare)(\ ([0-9a-f]{64})\ ([1-9][0-9]{0,15})\ ([a-z0-9]{3,16}))?$ ]]; then job refused request; return 0; fi
  JOB_ID=${BASH_REMATCH[1]} t=${BASH_REMATCH[2]} JOB_OP=${BASH_REMATCH[3]} arg=${BASH_REMATCH[4]}
  local id=${BASH_REMATCH[5]} bytes=${BASH_REMATCH[6]} n=${BASH_REMATCH[7]}
  if grep -qxF "$JOB_ID" "$HOST/seen"; then return 0; fi # one request, one run
  { tail -n 199 "$HOST/seen"; echo "$JOB_ID"; } > "$HOST/seen.tmp" && mv "$HOST/seen.tmp" "$HOST/seen"
  if { [ "$JOB_OP" = prepare ] && [ -z "$arg" ]; } || { [ "$JOB_OP" != prepare ] && [ -n "$arg" ]; }; then job refused request; return 0; fi
  if [ $(($(now_ms) - 10#$t)) -gt 120000 ] || [ $((10#$t - $(now_ms))) -gt 5000 ]; then job refused expired; return 0; fi
  if [ "$JOB_OP" = list ]; then
    last=$(stat -c %Y "$HOST/disks.json" 2>/dev/null || echo 0); [ $(($(date +%s) - last)) -ge 5 ] || sleep "${FUBS_DISK_PAUSE:-3}" # many requests must not keep the disks busy
    disks_list; job done; return 0
  fi
  JOB_DISK=$n
  disk_lock || { job refused busy; return 0; }
  if [ "$JOB_OP" = default ]; then
    [ -s "$DIR/recordings.path" ] || { disks_list; job done; return 0; }
    job running restart; if record_to default; then disks_list; job done; else job failed "$WHY"; fi; return 0
  fi
  if [ "$JOB_OP" = grow ]; then if grow; then disks_list; job done; else disks_list; job failed "$WHY"; fi; return 0; fi
  job running check
  if ! prepare "$n" "$id" "$bytes"; then job "$(case $WHY in format | mount) echo failed ;; *) echo refused ;; esac)" "$WHY"; disks_list; return 0; fi
  job running restart
  if record_to "$PLACE"; then disks_list; job done; else disks_list; job failed "$WHY"; fi
}
disks_show() {
  local n st
  for n in $(disk_names); do
    st=$(disk_state "$n") || st=unsure
    printf '%-10s %6s GB  %-28s %s\n' "$n" $((($(disk_bytes "$n") + 500000000) / 1000000000)) "$(sys "$n" device/model)" "$([ "$st" = ok ] && echo "empty: can be prepared" || echo "not offered: $(why_text "$st")")"
  done
}
prepare_by_hand() {
  local n=$1 id b want got
  disk_names | grep -xF -- "$n" >/dev/null || die "no such disk: see sudo fubs-meet disks"
  id=$(disk_id "$n") || die "$(why_text noid)"; b=$(disk_bytes "$n"); want="$n $(((b + 500000000) / 1000000000)) GB"
  echo "The disk is formatted for recordings, and the server restarts (running meetings reconnect)."
  read -r -p "Type \"$want\" to go on: " got; [ "$got" = "$want" ] || die "not the same; nothing was changed"
  disk_lock || die "$(why_text busy)"
  JOB_ID=""; JOB_OP=prepare; JOB_DISK=$n
  prepare "$n" "$id" "$b" || { job refused "$WHY"; die "$n was not prepared: $WHY_TEXT"; }
  record_to "$PLACE" || { job failed "$WHY"; die "$WHY_TEXT"; }
  job done; say "new recordings are written to $PLACE"
}
# The ways to this server, the safest first (Settings → Network → Ways in shows and changes the same).
address() {
  local ctl="docker exec $NAME node /opt/fubs/runtime/ctl.mjs ways"
  case "${1:-}" in
    "") $ctl; cat <<'WAYS'

  Safest first; none of them is compulsory:
  1. sudo fubs-meet address domain meet.example.com   a name; then choose the certificate in the panel (Settings → Network)
  2. https://<IP of this server>/                      always on, encrypted, the browser warns until the authority file is installed
     sudo fubs-meet address add <name or IP>           one more name or address, for example of a VPN or a second line
  3. sudo fubs-meet address https-port 8443            another port where 443 is taken (http-port for the other one)
  4. sudo fubs-meet address plain on                   without encryption, only inside your network, never from outside. NOT SAFE
     sudo fubs-meet address plain off | remove <name> | domain ""
WAYS
      return ;;
    https-port | http-port) [[ ${2:-} =~ ^[0-9]{1,5}$ ]] || die "usage: sudo fubs-meet address $1 <number>"
      ! port_used "$2" || die "port $2 is already used on this server: sudo ss -lntp" ;;
    plain) if [ "${2:-}" = on ]; then
        echo "Without encryption everybody who can listen on the way reads passwords and messages. Browsers give no camera and"
        echo "microphone on such an address; the programs for Android and Windows work after a question."
        [ "${3:-}" = --yes ] || { local a; read -r -p "Switch it on? [y/N] " a; [ "$a" = y ] || exit 0; }
      fi ;;
    domain | add | remove) ;;
    *) die "usage: sudo fubs-meet address (shows the ways)" ;;
  esac
  $ctl "$1" "${2:-}" || exit 1
  case $1 in https-port | http-port) open_port "$2/tcp" ;; esac
}
port_used() { # by any program on this server; without ss a connection to it tells
  if command -v ss >/dev/null; then ss -Hltn 2>/dev/null | awk '{print $4}' | grep -q ":$1\$"; else (exec 3<>"/dev/tcp/127.0.0.1/$1") 2>/dev/null; fi
}
open_port() { # in the firewall of this server, if it is on
  if command -v ufw >/dev/null && ufw status 2>/dev/null | grep -q "Status: active"; then ufw allow "$1" comment "FUBS Meet" >/dev/null || true; fi
  if command -v firewall-cmd >/dev/null && firewall-cmd --state >/dev/null 2>&1; then firewall-cmd -q --permanent --add-port="$1" || true; firewall-cmd -q --reload || true; fi
}
show_access() {
  local ip w; ip=$(hostname -I | awk '{print $1}')
  echo
  echo "  Open one of these addresses. No domain name is needed; without one the browser warns once, which is expected:"
  if w=$(docker exec $NAME node /opt/fubs/runtime/ctl.mjs ways 2>/dev/null) && [ -n "$w" ]; then echo "$w"; else echo "  https://$ip/"; fi
  echo "  Other ways (a name, another port, without encryption): sudo fubs-meet address"
  echo
  # The first password is made by chance for this server alone. It is shown only while it still opens the account.
  local first; first=$(docker exec $NAME node /opt/fubs/runtime/ctl.mjs first 2>/dev/null || true)
  if [ -n "$first" ]; then
    echo "  License:   the first page asks for your email address; the key comes there"
    echo "  Sign in:   $first"
    echo "             made for this server only; choose your own under Account, then this line disappears"
  else
    echo "  Sign in:   as before; accounts and passwords were kept (forgotten: sudo fubs-meet password)"
  fi
  echo "  Then:      Monitoring → Troubleshooter, Logs, Network (domain, HTTPS, ports), Help & apps"
  echo
}

case "${1:-help}" in
  status)
    echo "version: $(current)"; docker ps -a --filter name=^$NAME\$ --format 'container: {{.Status}}'
    curl -fs -o /dev/null http://127.0.0.1:3000/ && echo "web: answering" || echo "web: not answering" ;;
  start) docker start $NAME >/dev/null && wait_up && say "started" ;;
  stop) docker stop -t 20 $NAME >/dev/null && say "stopped" ;;
  restart) docker restart -t 20 $NAME >/dev/null && wait_up && say "restarted" ;;
  repair) # the program with fresh files from its image; accounts, data and settings stay
    ! panel_shell || by_itself "$@"
    say "Starting version $(current) with fresh files"; run "$(current)"; wait_up
    if docker exec $NAME sh -c 'command -v fubs-core >/dev/null && fubs-core check --data /data --files /opt/fubs/files.list' 2>/dev/null | grep -q '"why":"changed"'; then die "the files of the program on the disk of this server are damaged themselves. Look at the system log for errors of the disk (sudo dmesg), then ask support"; fi
    say "the program is as it was delivered" ;;
  logs) docker logs --tail "${2:-200}" -f $NAME ;;
  password) docker exec $NAME node /opt/fubs/runtime/ctl.mjs password "${2:-admin}"
    echo "All sessions of this account were signed out." ;;
  address-rules-off) docker exec $NAME node /opt/fubs/runtime/ctl.mjs gate ;;
  two-step-off) docker exec $NAME node /opt/fubs/runtime/ctl.mjs twostep "${2:-admin}" ;;
  users) docker exec $NAME node /opt/fubs/runtime/ctl.mjs users ;;
  license) docker exec $NAME node /opt/fubs/runtime/ctl.mjs license "${@:2}" ;;
  backup) f=$(backup) && say "backup: $f" ;;
  backups) ls -lh "$DIR/data/backups"; echo; ls -lh "$DIR/snapshots" 2>/dev/null || true ;;
  snapshot) f=$(snapshot manual) && say "full copy: $f" ;;
  restore-all)
    [ -n "${2:-}" ] || { ls -1 "$DIR/snapshots"; die "usage: sudo fubs-meet restore-all <file from the list above>"; }
    src=$2; [ -f "$src" ] || src="$DIR/snapshots/$2"; [ -f "$src" ] || die "no such copy: $2"
    ! panel_shell || by_itself "$@"
    say "Saving the current state first"; snapshot before-restore >/dev/null || true
    docker stop -t 20 $NAME >/dev/null || true
    rm -f "$DIR/data/meet.db-wal" "$DIR/data/meet.db-shm"
    tar -C "$DIR" -xzf "$src"
    docker start $NAME >/dev/null && wait_up && say "restored everything from $(basename "$src")" ;;
  restore)
    [ -n "${2:-}" ] || { ls -1 "$DIR/data/backups"; die "usage: sudo fubs-meet restore <file from the list above>"; }
    src=$2; [ -f "$src" ] || src="$DIR/data/backups/$2"; [ -f "$src" ] || die "no such backup: $2"
    ! panel_shell || by_itself "$@"
    say "Saving the current database first"; backup || true
    docker stop -t 20 $NAME >/dev/null || true
    cp "$src" "$DIR/data/meet.db.restore" && rm -f "$DIR/data/meet.db-wal" "$DIR/data/meet.db-shm"
    mv "$DIR/data/meet.db.restore" "$DIR/data/meet.db"; chmod 600 "$DIR/data/meet.db"
    docker start $NAME >/dev/null && wait_up && say "restored $(basename "$src")" ;;
  update)
    # Out of the command line of the panel: the restart of the server closes that window and would end the update in the middle.
    ! panel_shell || by_itself "$@"
    # The panel shows an update that was started by hand like one of its own.
    [ -n "${FUBS_STATUS:-}" ] || export FUBS_STATUS=1 FUBS_BY=terminal
    # First the newest version of this tool, then the update itself with it.
    if [ "${2:-}" != --image ] && [ -z "${FUBS_REFRESHED:-}" ]; then refresh_tools; FUBS_REFRESHED=1 exec /usr/local/bin/fubs-meet "$@"; fi
    shift; if [ "${1:-}" = --ready ]; then ready "${2:-}"; else update "$@"; fi ;;
  _panel) # started by systemd when the web panel asks for an update
    exec 9>/run/fubs-meet-update.lock; flock -n 9 || exit 0
    req="$DIR/data/update/request"; [ -f "$req" ] || exit 0
    v=$(sed -n 's/.*"version":"\([0-9][0-9.]*\)".*/\1/p' "$req"); a=$(sed -n 's/.*"at":\([0-9]\{1,15\}\)[,}].*/\1/p' "$req")
    r=$(grep -c '"ready":true' "$req" || true); x=$(grep -c '"box":true' "$req" || true); b=$(grep -c '"back":true' "$req" || true); c=$(sed -n 's/.*"copy":"\(fubs-meet-[A-Za-z0-9._-]*\.tar\.gz\)".*/\1/p' "$req")
    ! grep -q '"copy"' "$req" || [ -n "$c" ] || { rm -f "$req"; exit 1; }; rm -f "$req" # a copy with a strange name: nothing at all
    export FUBS_STATUS=1 FUBS_ASK=${a:-0}
    if [ "$b" = 1 ]; then [[ $v =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || exit 0; back "$v" "$c"; exit 0; fi
    # A terminal gets the proxy of this machine at sign-in; a service of the system does not. The same way out for both.
    while IFS='=' read -r k val; do k=${k#export }; val=${val%[\"\']}; val=${val#[\"\']}; [ -n "${!k:-}" ] || export "$k=$val"
    done < <(grep -hiE '^(export )?(https?|all|no)_proxy=' "${FUBS_ENV_FILE:-/etc/environment}" 2>/dev/null || true)
    if [ "$x" != 0 ]; then export FUBS_BOX=1; exec /usr/local/bin/fubs-meet update; fi # no version: never an older one than the running one
    if [ "$r" != 0 ]; then exec /usr/local/bin/fubs-meet update --ready $v; fi
    exec /usr/local/bin/fubs-meet update $v ;;
  rollback)
    [ -n "${2:-}" ] || die "usage: sudo fubs-meet rollback <version>"
    [[ $2 =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "not a version: $2"
    if [ -n "${3:-}" ]; then echo "Accounts, meetings, chats and settings go back to the day of this copy; what came later is only in the full copy made now."; [ -n "${FUBS_YES:-}" ] || { read -r -p "Type yes to go on: " a; [ "$a" = yes ] || exit 0; }; fi
    ! panel_shell || by_itself "$@"
    [ -n "${FUBS_STATUS:-}" ] || export FUBS_STATUS=1 FUBS_BY=terminal
    back "$2" "${3:-}" ;;
  _run) unset FUBS_PANEL_SHELL; panel_shell() { return 1; }; run "$2" ;; # see run
  _facts) facts ;;
  _port) open_port "$2" ;;
  _used) port_used "$2" ;;
  _installed) ver=$2; from=${3:-}; OP=$([ -n "$from" ] && echo update || echo install); history done "" ;;
  recordings) # where new recordings are written
    case "${2:-}" in
      "") if [ -s "$DIR/recordings.path" ]; then echo "$(cat "$DIR/recordings.path")"; else echo "$DIR/data/recordings"; fi; exit 0 ;;
      default) ;;
      /*) [ -d "$2" ] || die "no such folder: $2" ;;
      *) die "usage: sudo fubs-meet recordings <folder on the other disk, starting with /> | default" ;;
    esac
    record_to "$2" || die "$WHY_TEXT"
    say "new recordings are written to $(cat "$DIR/recordings.path" 2>/dev/null || echo "$DIR/data/recordings"). Older ones stay where they are." ;;
  disks) disks_show ;;
  grow-disk) grow_by_hand ;;
  prepare-disk) [ -n "${2:-}" ] || die "usage: sudo fubs-meet prepare-disk <name from: sudo fubs-meet disks>"; prepare_by_hand "$2" ;;
  terminal)
    case "${2:-}" in
      on)
        echo "An owner can then open the command line of this server in the web panel, as root, with the owner's password. Whoever has"
        echo "that password has the whole server. Allow owners only from known addresses, and use two-step sign-in."
        [ "${3:-}" = --yes ] || { read -r -p "Switch it on? [y/N] " a; [ "$a" = y ] || exit 0; }
        shell_on; say "on: Maintenance → Command line in the panel. Off again: sudo fubs-meet terminal off" ;;
      off) shell_off; mkdir -p "$HOST"; echo hand > "$HOST/shell-off"; say "off. Open windows were closed. Updates leave it off; on again: sudo fubs-meet terminal on" ;;
      auto) # by the installer: not where it was switched off by hand, and never a reason for an installation to fail
        [ "$(cat "$HOST/shell-off" 2>/dev/null)" != hand ] || exit 0
        if miss=$(shell_can); then (shell_on) || echo start > "$HOST/shell-off"; else echo "needs:$miss" > "$HOST/shell-off"; fi ;;
      *) if systemctl is-active -q fubs-meet-shell.socket 2>/dev/null; then echo "on"; else echo "off"; fi; echo "usage: sudo fubs-meet terminal on | off" ;;
    esac ;;
  _shell) shell_serve ;; # started by systemd for the command line in the panel
  _disk) disk_panel ;; # started by systemd when the web panel asks for the list of disks or for one to be prepared
  info) show_access ;;
  address) address "${@:2}" ;;
  uninstall)
    read -r -p "Remove the server container and image? Data in $DIR stays. [y/N] " a; [ "$a" = y ] || exit 0
    docker rm -f $NAME >/dev/null 2>&1 || true; docker images -q fubs-meet | xargs -r docker rmi -f >/dev/null
    shell_off
    rm -f /usr/local/bin/fubs-meet; say "removed. Data kept in $DIR (delete it yourself if you want)" ;;
  _run) run "$2"; wait_up ;;
  _load) load_image "$2" ;;
  _fetch) fetch "${2:-}" ;;
  *) cat <<'EOF'
FUBS Meet server
  sudo fubs-meet status             version and health
  sudo fubs-meet info               address and first sign-in
  sudo fubs-meet address            the ways to this server, and changing them: name, IP, port, without encryption
  sudo fubs-meet logs [lines]       follow the server log
  sudo fubs-meet restart | stop | start
  sudo fubs-meet password [user]    set a new random password (default: admin)
  sudo fubs-meet address-rules-off  owners and administrators may sign in from every address again
  sudo fubs-meet two-step-off [user]  phone lost: the password alone signs in again
  sudo fubs-meet users              list accounts
  sudo fubs-meet terminal on | off  the command line of this server in the web panel (on; an owner opens it with their password)
  sudo fubs-meet license [email [organization]]   show the license, or register: the key is sent to this address
  sudo fubs-meet license <key>      enter a license key
  sudo fubs-meet recordings [folder|default]   write recordings to a folder on another disk
  sudo fubs-meet disks              the disks of this server, and which one can be prepared for recordings
  sudo fubs-meet grow-disk          let the server use the free rest of its own disk (after a virtual disk was enlarged)
  sudo fubs-meet prepare-disk <name>  format an empty disk and write recordings to it (Maintenance → Storage → Second disk)
  sudo fubs-meet update [version]   back up, install the latest (or given) version, go back if it fails
                                    (same as Maintenance → Updates in the web panel)
  sudo fubs-meet update --ready     download and check the latest version, install it later
  sudo fubs-meet update --image f   update from a downloaded image file
  sudo fubs-meet rollback <version> [full copy]
                                    go back to an earlier version; with a full copy also to the data of that day
                                    (same as Maintenance → Updates → History in the web panel)
  sudo fubs-meet backup | backups   make / list database backups (kept: 14)
  sudo fubs-meet restore <file>     restore a backup
  sudo fubs-meet snapshot           full copy: database, settings, IP, certificates, keys (kept: 10)
  sudo fubs-meet restore-all <file> put a full copy back
  sudo fubs-meet uninstall          remove the container (keeps data)
EOF
  ;;
esac
CLI
chmod 755 /usr/local/bin/fubs-meet

# ---- 3b. The updater: the web panel (Maintenance → Updates) asks it to update ------------------
HOST=/var/lib/fubs-meet-host; mkdir -p "$HOST"; chmod 755 "$HOST"; echo 0 > "$HOST/agent" # 0: disks can only be prepared by a command here
mkdir -p "$DIR/data/update"
if [ -n "${FUBS_MIRROR:-}" ]; then echo "${FUBS_MIRROR%/}/VERSION"; else echo "https://raw.githubusercontent.com/$REPO/main/release/VERSION"; fi > "$DIR/data/update/source"
echo "SECOND=${FUBS_SECOND:-}" > "$DIR/data/update/second"
if command -v systemctl >/dev/null && [ -d /run/systemd/system ]; then
  cat > /etc/systemd/system/fubs-meet-update.path <<UNIT
[Unit]
Description=FUBS Meet: watch for updates requested in the web panel
[Path]
PathChanged=$DIR/data/update/request
[Install]
WantedBy=multi-user.target
UNIT
  cat > /etc/systemd/system/fubs-meet-update.service <<'UNIT'
[Unit]
Description=FUBS Meet: update requested in the web panel
After=docker.service
[Service]
Type=oneshot
ExecStart=/usr/local/bin/fubs-meet _panel
TimeoutStartSec=3600
UNIT
  # Maintenance → Storage → Second disk. The request file belongs to the app; "fubs-meet _disk" trusts nothing in it.
  cat > /etc/systemd/system/fubs-meet-disk.path <<UNIT
[Unit]
Description=FUBS Meet: watch for a disk request from the web panel
[Path]
PathChanged=$DIR/data/update/disk
[Install]
WantedBy=multi-user.target
UNIT
  cat > /etc/systemd/system/fubs-meet-disk.service <<'UNIT'
[Unit]
Description=FUBS Meet: list the disks or prepare an empty one for recordings
After=docker.service
StartLimitIntervalSec=0
[Service]
Type=oneshot
ExecStart=/usr/local/bin/fubs-meet _disk
TimeoutStartSec=3600
UNIT
  systemctl daemon-reload
  if systemctl enable --now fubs-meet-disk.path >/dev/null 2>&1; then echo 1 > "$HOST/agent"; else warn "could not start the disk helper (systemctl status fubs-meet-disk.path)"; fi
  if systemctl enable --now fubs-meet-update.path >/dev/null 2>&1; then echo 4 > "$DIR/data/update/agent"; else warn "could not start the updater (systemctl status fubs-meet-update.path)"; fi
  fubs-meet terminal auto || true
else
  warn "no systemd: updates from the web panel are off; use: sudo fubs-meet update"
fi
fubs-meet _facts >/dev/null 2>&1 || true
[ -n "$HOST_ONLY" ] && exit 0
OLD=$(docker inspect -f '{{.Config.Image}}' fubs-meet 2>/dev/null | sed 's/^fubs-meet://' || true)

# ---- 3c. An existing installation: keep everything, and save a full copy first ---------------
if [ -f "$DIR/data/meet.db" ] || [ -f "$DIR/data/settings.json" ]; then
  say "Existing installation found: saving a full copy first (nothing is reset)"
  snap=$(fubs-meet snapshot | sed -n 's/.*full copy: //p') || true
  [ -n "${snap:-}" ] && echo "  Copy:      $snap" || warn "could not save a full copy"
  echo "  Accounts, passwords, meetings, settings (domain, public IP, ports), certificates and keys are kept as they are."
fi

# ---- 4. The image ---------------------------------------------------------------------
if [ -n "$IMAGE_FILE" ]; then
  say "Loading $IMAGE_FILE"
  VER=$(fubs-meet _load "$IMAGE_FILE")
else
  say "Downloading FUBS Meet"
  VER=$(FORCE=1 fubs-meet _fetch)
fi
[ -n "$VER" ] || die "could not load the image"

# ---- 5. Firewall on this server (ufw), if it is on ----------------------------------
if command -v ufw >/dev/null && ufw status | grep -q "Status: active"; then
  say "Opening ports in ufw"
  for p in 80/tcp 443/tcp 7881/tcp 7882/udp 3478/udp 5349/tcp; do ufw allow "$p" comment "FUBS Meet" >/dev/null; done
fi
if command -v firewall-cmd >/dev/null && firewall-cmd --state >/dev/null 2>&1; then
  say "Opening ports in firewalld"
  for p in 80/tcp 443/tcp 8080/tcp 7881/tcp 7882/udp 3478/udp 5349/tcp; do firewall-cmd -q --permanent --add-port="$p" || true; done
  firewall-cmd -q --reload || true
fi

# ---- 6. Ports in use? -------------------------------------------------------------------
if docker ps -q --filter name=^fubs-meet\$ | grep -q .; then :; else
  busy=$(ss -Hltnu 2>/dev/null | awk '{print $1" "$5}' | grep -E '(tcp .*:(80|443|7881|2019|3000|7880)|udp .*:(7882|3478))$' || true)
  # A new installation goes on beside another web server: the two ports of the pages move to free ones.
  if [ ! -f "$DIR/data/settings.json" ] && { fubs-meet _used 443 || fubs-meet _used 80; }; then
    free() { local p; for p in "$@"; do fubs-meet _used "$p" || { echo "$p"; return; }; done; echo "$1"; }
    ports="$(free 443 8443 9443 10443) $(free 80 8088 8880 9080)"; echo "$ports" > "$DIR/data/first-ports"
    say "Port 80 or 443 belongs to another program here: the pages use ${ports% *} (HTTPS) and ${ports#* } (HTTP)"
    for p in $ports; do fubs-meet _port "$p/tcp"; done
    busy=$(echo "$busy" | grep -vE '^tcp .*:(80|443)$' || true)
  fi
  [ -n "$busy" ] && warn "these ports are already used on this server (stop that service or change ports later in the panel):"$'\n'"$busy"
fi

# ---- 7. Start -------------------------------------------------------------------------
say "Starting FUBS Meet $VER"
fubs-meet _run "$VER"
[ "$VER" = "$OLD" ] || fubs-meet _installed "$VER" "$OLD" || true
for _ in $(seq 1 30); do docker exec fubs-meet node /opt/fubs/runtime/ctl.mjs first >/dev/null 2>&1 && break; sleep 1; done
say "FUBS Meet $VER is running"
# The license is asked for on the first page in the browser. Only for installations by script: --email registers from here.
if [ -n "$LIC_EMAIL" ]; then
  for _ in $(seq 1 15); do fubs-meet license >/dev/null 2>&1 && break; sleep 1; done
  lic=$(fubs-meet license "$LIC_EMAIL" "$LIC_ORG") && echo "$lic" | sed 's/^/  /' || warn "no license yet: open the address below in a browser and enter it there"
fi
fubs-meet info
echo "  Manage:    sudo fubs-meet help"
