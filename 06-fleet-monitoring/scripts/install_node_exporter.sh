#!/usr/bin/env bash
# Install node_exporter as a hardened systemd service on Ubuntu or Debian.
# Online:  sudo ./install_node_exporter.sh
# Offline: copy the release tarball next to this script first, then run the same command.
set -Eeuo pipefail

VERSION="${VERSION:-1.8.2}"
ARCH="$(dpkg --print-architecture 2>/dev/null || echo amd64)"
TARBALL="node_exporter-${VERSION}.linux-${ARCH}.tar.gz"
URL="https://github.com/prometheus/node_exporter/releases/download/v${VERSION}/${TARBALL}"
HERE="$(cd "$(dirname "$0")" && pwd)"

[[ $EUID -eq 0 ]] || { echo "run as root" >&2; exit 1; }

workdir="$(mktemp -d)"; trap 'rm -rf "$workdir"' EXIT
if [[ -f "$HERE/$TARBALL" ]]; then
  cp "$HERE/$TARBALL" "$workdir/"
else
  curl -fsSL -o "$workdir/$TARBALL" "$URL"
fi
tar -xzf "$workdir/$TARBALL" -C "$workdir"
install -m 0755 "$workdir/node_exporter-${VERSION}.linux-${ARCH}/node_exporter" /usr/local/bin/node_exporter

id node_exporter &>/dev/null || useradd --system --no-create-home --shell /usr/sbin/nologin node_exporter

cat > /etc/systemd/system/node_exporter.service <<UNIT
[Unit]
Description=Prometheus node_exporter
After=network-online.target
Wants=network-online.target

[Service]
User=node_exporter
Group=node_exporter
ExecStart=/usr/local/bin/node_exporter --web.listen-address=:9100
Restart=on-failure
NoNewPrivileges=true
ProtectSystem=strict
ProtectHome=read-only
PrivateTmp=true

[Install]
WantedBy=multi-user.target
UNIT

systemctl daemon-reload
systemctl enable --now node_exporter
sleep 1
metrics="$(curl -fsS localhost:9100/metrics)"
grep -q '^node_exporter_build_info' <<<"$metrics" && echo "node_exporter ${VERSION} is running on :9100"
