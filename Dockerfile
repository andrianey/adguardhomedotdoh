# ============================================================================
# AdGuardHome + DoT + DoH using Wolfi Base Image
# Components: AdGuard Home, Stubby (DoT), Unbound, Cloudflared (DoH)
# 
# Uses Debian for builder stages (glibc compatible) and Wolfi for final image
# ============================================================================

# -----------------------------------------------------------------------------
# Stage 1: Source for AdGuard Home (Edge/Nightly for latest fixes)
# -----------------------------------------------------------------------------
FROM adguard/adguardhome:edge AS adguard_source

# -----------------------------------------------------------------------------
# Stage 2: Build dnsproxy from source (Fixes CVEs in deps and Go stdlib)
# -----------------------------------------------------------------------------
FROM golang:1.27-alpine AS builder_dnsproxy

# Allow the toolchain to auto-upgrade if upstream go.mod requires a newer Go
ENV GOTOOLCHAIN=auto

RUN apk add --no-cache git

WORKDIR /src/dnsproxy
# Clone latest source and fetch all tags
ARG DNSPROXY_VERSION=unknown
RUN [ "${DNSPROXY_VERSION}" != "unknown" ] || { echo "ERROR: build-arg DNSPROXY_VERSION is required"; exit 1; }; \
    git clone --branch "${DNSPROXY_VERSION}" --depth 1 https://github.com/AdguardTeam/dnsproxy.git . && \
    git describe --tags --always > /tmp/dnsproxy_version && \
    git rev-parse --short HEAD > /tmp/dnsproxy_revision && \
    git rev-parse --abbrev-ref HEAD > /tmp/dnsproxy_branch && \
    git log -1 --format=%ct > /tmp/dnsproxy_committime
# Force update quic-go to fix CVE-2025-64702
RUN --mount=type=cache,target=/go/pkg/mod \
    --mount=type=cache,target=/root/.cache/go-build \
    go get github.com/quic-go/quic-go@latest && go mod tidy
# Extract version info from git and write to a file for label injection
# Fallbacks keep the captured files non-empty even if git metadata is unavailable.
RUN --mount=type=cache,target=/go/pkg/mod \
    --mount=type=cache,target=/root/.cache/go-build \
    VERSION=$(cat /tmp/dnsproxy_version 2>/dev/null || true); \
    [ -n "$VERSION" ] || VERSION="unknown"; \
    REVISION=$(cat /tmp/dnsproxy_revision 2>/dev/null || true); \
    [ -n "$REVISION" ] || REVISION="unknown"; \
    BRANCH=$(cat /tmp/dnsproxy_branch 2>/dev/null || true); \
    [ -n "$BRANCH" ] || BRANCH="unknown"; \
    COMMIT_TIME=$(cat /tmp/dnsproxy_committime 2>/dev/null || true); \
    [ -n "$COMMIT_TIME" ] || COMMIT_TIME="0"; \
    printf '%s\n' "$VERSION" > /tmp/dnsproxy_version; \
    printf '%s\n' "$REVISION" > /tmp/dnsproxy_revision; \
    go build -trimpath -v -ldflags "-s -w \
    -X github.com/AdguardTeam/golibs/version.version=${VERSION} \
    -X github.com/AdguardTeam/golibs/version.revision=${REVISION} \
    -X github.com/AdguardTeam/golibs/version.branch=${BRANCH} \
    -X github.com/AdguardTeam/golibs/version.committime=${COMMIT_TIME}" \
    -o /usr/local/bin/dnsproxy .

# Download root.hints for Unbound
RUN wget -O /tmp/root.hints https://www.internic.net/domain/named.root

# -----------------------------------------------------------------------------
# Stage 3: Builder stage for Unbound (compiled with Redis cachedb support)
# -----------------------------------------------------------------------------
FROM debian:bookworm-slim AS builder_unbound

RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential \
    libssl-dev \
    libevent-dev \
    libexpat1-dev \
    libhiredis-dev \
    bison \
    flex \
    wget \
    ca-certificates \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /tmp/unbound
# Unbound version Latest — extract version string and save for label injection
RUN wget https://www.nlnetlabs.nl/downloads/unbound/unbound-latest.tar.gz \
    && tar -xzf unbound-latest.tar.gz \
    && rm unbound-latest.tar.gz \
    && UNBOUND_DIR=$(ls -d unbound-*/ | head -n1) \
    && UNBOUND_VERSION=$(echo "$UNBOUND_DIR" | sed 's/unbound-//;s|/||') \
    && echo "${UNBOUND_VERSION}" > /tmp/unbound_version \
    && cd "$UNBOUND_DIR" \
    && ./configure \
    --prefix=/usr \
    --sysconfdir=/etc \
    --localstatedir=/var \
    --with-libevent \
    --with-libhiredis \
    --enable-cachedb \
    --with-pidfile=/run/unbound.pid \
    && make -j$(nproc) \
    && make install DESTDIR=/tmp/unbound/install

# Prepare libraries for copy (handle multi-arch path)
RUN mkdir -p /output/lib \
    && cp /usr/lib/*/libhiredis.so* /output/lib/ \
    && cp /usr/lib/*/libevent* /output/lib/

# -----------------------------------------------------------------------------
# Stage 4: Final image using Wolfi
# -----------------------------------------------------------------------------
FROM cgr.dev/chainguard/wolfi-base:latest AS final

# Inject component versions captured in builder stages as build args, then as labels

# --- Image metadata -------------------------------------------------------
# Version ARGs are supplied by CI from the inspect-image built just before this
# one, so the labels carry real versions instead of "unknown". The defaults let
# a plain `docker build .` still work without them.
ARG ADGUARDHOME_VERSION="unknown"
ARG DNSPROXY_VERSION="unknown"
ARG DNSPROXY_REVISION="unknown"
ARG UNBOUND_VERSION="unknown"
ARG BUILD_DATE=""
ARG VCS_REF=""
ARG BRANCH=""

# Exactly one key per label. Docker keeps the LAST occurrence of a duplicated
# key, which is how this image previously shipped the wrong title and a
# gitlab.com source. The wolfi base also carries Chainguard's own vendor /
# authors / url labels; they are re-declared here so `docker inspect` attributes
# the image to us rather than to Chainguard.
LABEL maintainer="andrianey"
LABEL org.opencontainers.image.title="AdGuard Home DoH/DoT (Hardened-Wolfi)"
LABEL org.opencontainers.image.description="Maximum security: Wolfi base + non-root + source builds"
LABEL org.opencontainers.image.source="https://github.com/andrianey/adguardhomedotdoh"
LABEL org.opencontainers.image.url="https://github.com/andrianey/adguardhomedotdoh"
LABEL org.opencontainers.image.documentation="https://github.com/andrianey/adguardhomedotdoh"
LABEL org.opencontainers.image.vendor="andrianey"
LABEL org.opencontainers.image.authors="andrianey"
LABEL org.opencontainers.image.licenses="MIT"
LABEL org.opencontainers.image.version="${ADGUARDHOME_VERSION}"
LABEL org.opencontainers.image.revision="${VCS_REF}"
LABEL org.opencontainers.image.created="${BUILD_DATE}"
LABEL org.opencontainers.image.ref.name="${BRANCH}"
LABEL org.label-schema.adguardhome.version="${ADGUARDHOME_VERSION}"
LABEL org.label-schema.dnsproxy.version="${DNSPROXY_VERSION}"
LABEL org.label-schema.dnsproxy.revision="${DNSPROXY_REVISION}"
LABEL org.label-schema.unbound.version="${UNBOUND_VERSION}"

# OCI standard labels

# Component version labels (inspectable via: docker inspect <image> | grep label)

# Install runtime dependencies from Wolfi repos with CVE-aware upgrades
RUN set -eux; \
    apk update; \
    apk upgrade --no-cache; \
    apk add --no-cache \
      bash \
      ca-certificates \
      openssl \
      libevent \
      valkey \
      tini \
      tzdata \
      libssl3 \
      libcap-utils \
      libexpat1 \
      shadow \
      su-exec \
      netcat-openbsd; \
    apk audit --update-cache --no-cache --repository https://packages.wolfi.dev/os \
      | tee /tmp/apk-audit.log \
      || true; \
      rm -f /tmp/apk-audit.log

# Create non-root user
RUN groupadd -r adguard && \
    useradd --no-log-init -r -g adguard -u 1000 adguard

# Create necessary directories and device nodes
RUN mkdir -p /opt/adguardhome/conf \
    && mkdir -p /opt/adguardhome/work \
    && mkdir -p /var/lib/unbound \
    && mkdir -p /usr/local/var/run \
    && mkdir -p /var/log \
    && mkdir -p /usr/local/lib \
    && mkdir -p /dev \
    && mknod -m 666 /dev/null c 1 3 2>/dev/null || true

# Copy AdGuard Home from source stage
COPY --from=adguard_source /opt/adguardhome/AdGuardHome /opt/adguardhome/AdGuardHome

# Capture AdGuard Home version into a file for CI/badge metadata (must never fail the build)
RUN AGH_OUT=$(/opt/adguardhome/AdGuardHome --version 2>&1 || true); \
    AGH_VER=$(printf '%s\n' "$AGH_OUT" | grep -oE 'v[0-9]+\.[0-9]+\.[0-9]+[^ ]*' | head -n1 || true); \
    [ -n "$AGH_VER" ] || AGH_VER=$(printf '%s\n' "$AGH_OUT" | grep -oE '[0-9]+\.[0-9]+\.[0-9]+[^ ]*' | head -n1 || true); \
    [ -n "$AGH_VER" ] || AGH_VER=$(printf '%s\n' "$AGH_OUT" | grep -m1 -E '[^[:space:]]' || true); \
    [ -n "$AGH_VER" ] || AGH_VER="unknown"; \
    printf '%s\n' "$AGH_VER" > /tmp/adguardhome_version; \
    echo "AdGuardHome version: $AGH_VER"

# Copy dnsproxy from builder_dnsproxy
COPY --from=builder_dnsproxy /usr/local/bin/dnsproxy /usr/local/bin/dnsproxy
# Copy version files from builder stages
COPY --from=builder_dnsproxy /tmp/dnsproxy_version /tmp/dnsproxy_version
COPY --from=builder_dnsproxy /tmp/dnsproxy_revision /tmp/dnsproxy_revision
COPY --from=builder_unbound /tmp/unbound_version /tmp/unbound_version

# Copy root.hints for Unbound
COPY --from=builder_dnsproxy /tmp/root.hints /var/lib/unbound/root.hints

# Copy Unbound from builder_unbound
COPY --from=builder_unbound /tmp/unbound/install/usr/sbin/unbound /usr/sbin/unbound
COPY --from=builder_unbound /tmp/unbound/install/usr/sbin/unbound-anchor /usr/sbin/unbound-anchor
COPY --from=builder_unbound /tmp/unbound/install/usr/sbin/unbound-control /usr/sbin/unbound-control
COPY --from=builder_unbound /tmp/unbound/install/usr/sbin/unbound-checkconf /usr/sbin/unbound-checkconf
COPY --from=builder_unbound /tmp/unbound/install/usr/lib/libunbound.so* /usr/local/lib/
COPY --from=builder_unbound /output/lib/libhiredis.so* /usr/local/lib/
COPY --from=builder_unbound /output/lib/libevent* /usr/local/lib/

# Copy configuration files
COPY unbound/unbound.conf /etc/unbound/unbound.conf

# Check configuration files for windows line endings
RUN sed -i 's/\r$//' /etc/unbound/unbound.conf

# Copy entrypoint script
COPY entrypoint.sh /opt/entrypoint.sh
RUN sed -i 's/\r$//' /opt/entrypoint.sh && chmod +x /opt/entrypoint.sh

# Set permissions and capabilities
RUN chown -R adguard:adguard /opt/adguardhome \
    && chown -R adguard:adguard /var/lib/unbound \
    && chown -R adguard:adguard /etc/unbound \
    && chown -R adguard:adguard /var/log \
    && chown adguard:adguard /opt/entrypoint.sh \
    && chmod 700 /opt/adguardhome/work \
    && chmod 755 /opt/adguardhome/AdGuardHome \
    && chmod 755 /usr/local/bin/dnsproxy \
    && setcap 'cap_net_bind_service=+ep' /opt/adguardhome/AdGuardHome \
    && setcap 'cap_net_bind_service=+ep' /usr/sbin/unbound \
    && setcap 'cap_net_bind_service=+ep' /usr/local/bin/dnsproxy

# Capture Unbound version (progressive fallbacks; keeps the builder-captured value if the binary check fails)
RUN UNBOUND_OUT=$(LD_LIBRARY_PATH=/usr/local/lib /usr/sbin/unbound -V 2>&1 || true); \
    UNBOUND_VER=$(printf '%s\n' "$UNBOUND_OUT" | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -n1 || true); \
    [ -n "$UNBOUND_VER" ] || UNBOUND_VER=$(printf '%s\n' "$UNBOUND_OUT" | grep -m1 -iE 'version' | grep -oE '[0-9]+\.[0-9]+[^ ]*' | head -n1 || true); \
    [ -n "$UNBOUND_VER" ] || UNBOUND_VER=$(printf '%s\n' "$UNBOUND_OUT" | grep -m1 -E '[^[:space:]]' || true); \
    [ -n "$UNBOUND_VER" ] || UNBOUND_VER=$(tr -d '\n\r ' < /tmp/unbound_version 2>/dev/null || true); \
    [ -n "$UNBOUND_VER" ] || UNBOUND_VER="unknown"; \
    printf '%s\n' "$UNBOUND_VER" > /tmp/unbound_version; \
    echo "Unbound version: $UNBOUND_VER"

# Expose ports
# DNS (TCP/UDP)
EXPOSE 53/tcp 53/udp \
    67/udp \
    68/udp \
    80/tcp \
    443/tcp 443/udp \
    853/tcp 853/udp \
    3000/tcp 3000/udp \
    5443/tcp 5443/udp \
    6060/tcp

# Volumes for persistent data
VOLUME ["/opt/adguardhome/conf", "/opt/adguardhome/work"]

# Run as root initially to allow entrypoint to drop privileges
USER root

# Use tini as init system
ENTRYPOINT ["/sbin/tini", "--", "/opt/entrypoint.sh"]