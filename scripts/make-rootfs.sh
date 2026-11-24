#!/bin/sh
# Assemble the root filesystem of the distroless runtime image (the pattern
# of ADR-0050, ePDG). Runs in the build stage of the Dockerfile.
#
#   make-rootfs.sh <release-dir> <release-version> <rootfs-dir> <uid>
#
# The result contains the release with its bundled ERTS under /opt/<release>,
# the shared libraries it needs, the CA bundle, and nothing else: no shell,
# no package manager. The release runs as <uid>.
set -eu

REL="$1"
VSN="$2"
ROOT="$3"
RUN_UID="$4"
NAME="$(basename "$REL")"
APP="$ROOT/opt/$NAME"

mkdir -p "$APP" "$ROOT/etc"
install -d -m 1777 "$ROOT/tmp"
install -d -o "$RUN_UID" -g "$RUN_UID" -m 0755 "$ROOT/data"
cp -a "$REL"/. "$APP"/

# Version-free paths, so the image entrypoint does not change with a bump.
ln -s "$(basename "$REL"/erts-*)" "$APP/erts"
[ -f "$APP/releases/$VSN/start.boot" ] || {
    echo "make-rootfs: no release $VSN in $REL" >&2; exit 1; }
ln -s "$VSN" "$APP/releases/current"
# The entrypoint always passes -config; a release without one gets an empty one.
[ -f "$APP/releases/$VSN/sys.config" ] || echo '[].' > "$APP/releases/$VSN/sys.config"

# Shared libraries: whatever the dynamic loader resolves for every ELF file
# of the release, plus the loader itself.
find "$APP" -type f \( -name '*.so' -o -perm -u+x \) | while read -r f; do
    ldd "$f" 2>/dev/null || true
done | awk '$3 ~ /^\// { print $3 } $1 ~ /^\/lib\/ld-/ { print $1 }' | sort -u |
while read -r lib; do
    install -D -m 0755 "$lib" "$ROOT$lib"
done

# libsctp is not a link-time dependency: the inet driver opens it at run
# time when an SCTP socket is created.
install -D -m 0755 /usr/lib/libsctp.so.1 "$ROOT/usr/lib/libsctp.so.1"

# CA certificates for TLS clients (ssl, httpc, hackney).
install -D -m 0644 /etc/ssl/certs/ca-certificates.crt "$ROOT/etc/ssl/certs/ca-certificates.crt"

# Name resolution without inet_gethost (it is started through /bin/sh).
cat > "$ROOT/etc/erl_inetrc" <<'EOF'
%% Name resolution of the distroless image (ADR-0050): /etc/hosts first, then
%% the name servers and search domains of /etc/resolv.conf. The default
%% method, native, starts inet_gethost through /bin/sh, which is not there.
{hosts_file, "/etc/hosts"}.
{resolv_conf, "/etc/resolv.conf"}.
{lookup, [file, dns]}.
EOF

printf 'root:x:0:0:root:/:/sbin/nologin\napp:x:%s:%s:app:/data:/sbin/nologin\n' \
    "$RUN_UID" "$RUN_UID" > "$ROOT/etc/passwd"
printf 'root:x:0:\napp:x:%s:\n' "$RUN_UID" > "$ROOT/etc/group"
