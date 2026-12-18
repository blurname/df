#!/bin/bash
set -euo pipefail

# Trim Go build cache on host macOS + running Docker containers with go-build-cache volumes.
# Default TTL: 24 hours (1440 min) instead of Go's hardcoded 5 days.
MAX_AGE_MIN="${GO_CACHE_MAX_AGE_MIN:-1440}"
HOST_MAX_MB="${GO_CACHE_HOST_MAX_MB:-4096}"
DOCKER_MAX_MB="${GO_CACHE_DOCKER_MAX_MB:-3072}"

export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"

# 1. Host Go build cache
HOST_CACHE="${GOCACHE:-$HOME/Library/Caches/go-build}"
if [ -d "$HOST_CACHE" ]; then
  find "$HOST_CACHE" -mindepth 2 -type f -mmin +"$MAX_AGE_MIN" -delete 2>/dev/null || true
  host_mb="$(du -smx "$HOST_CACHE" 2>/dev/null | awk '{print $1}')"
  if [ -n "${host_mb:-}" ] && [ "$host_mb" -gt "$HOST_MAX_MB" ]; then
    echo "[go-cache-trim] Host cache ${host_mb}MB > ${HOST_MAX_MB}MB, running go clean -cache"
    go clean -cache 2>/dev/null || true
  fi
fi

# 2. Running Docker containers mounting any *go-build-cache* volume
if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
  # Deduplicate by volume name so shared volumes are only trimmed once
  seen_vols=""
  while read -r cid; do
    [ -n "$cid" ] || continue
    while read -r vname vdest; do
      [ -n "$vname" ] || continue
      case "$vname" in
        *go-build-cache*)
          case " $seen_vols " in
            *" $vname "*) continue ;;
          esac
          seen_vols="$seen_vols $vname"
          docker exec "$cid" sh -c "
            [ -d \"$vdest\" ] || exit 0
            find \"$vdest\" -mindepth 2 -type f -mmin +$MAX_AGE_MIN -delete 2>/dev/null || true
            mb=\$(du -sm \"$vdest\" 2>/dev/null | awk '{print \$1}')
            if [ -n \"\${mb:-}\" ] && [ \"\$mb\" -gt \"$DOCKER_MAX_MB\" ]; then
              echo \"[go-cache-trim] Container $cid ($vname) \${mb}MB > ${DOCKER_MAX_MB}MB, running go clean -cache\"
              go clean -cache 2>/dev/null || true
            fi
          " 2>/dev/null || true
          ;;
      esac
    done < <(docker inspect -f '{{range .Mounts}}{{if eq .Type "volume"}}{{println .Name .Destination}}{{end}}{{end}}' "$cid" 2>/dev/null || true)
  done < <(docker ps -q 2>/dev/null || true)
fi
