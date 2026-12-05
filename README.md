# AdGuard Home with DoH/DoT Support

![Dashboard](https://raw.githubusercontent.com/andrianey/adguardhomedotdoh/refs/heads/latest/adguardhome-dashboard.jpg)

![Tech Logo](https://raw.githubusercontent.com/andrianey/adguardhomedotdoh/refs/heads/latest/tech-logo.png)

This project provides a custom Docker image for [AdGuard Home](https://github.com/AdguardTeam/AdGuardHome) pre-configured with **Unbound** (as a recursive DNS resolver) with Valkey in-memory cache (Redis replacement), and **dnsproxy** (for unified DoH/DoT upstream handling).

[GitHub](https://github.com/andrianey/adguardhomedotdoh) · [Docker Hub](https://hub.docker.com/r/andrianey/adguardhomedotdoh)

[![Docker Pulls (realtime)](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fhub.docker.com%2Fv2%2Frepositories%2Fandrianey%2Fadguardhomedotdoh&query=%24.pull_count&label=docker%20pulls&logo=docker&logoColor=white&color=0077CC&cacheSeconds=300)](https://hub.docker.com/r/andrianey/adguardhomedotdoh)

![dns-test](https://raw.githubusercontent.com/andrianey/adguardhomedotdoh/refs/heads/latest/dns-test.jpg)

---

## Available Image Tags


<!-- VERSIONS_TABLE_START -->
| Tag | AdGuardHome | Unbound | dnsproxy | Image Size | Description |
| :--- | :---: | :--- | :--- | :--- | :--- |
| `latest` | ![v1.0.1](https://img.shields.io/badge/-v1.0.1-6ABF4B) | ![1.26.2](https://img.shields.io/badge/-1.26.2-0077CC) | ![v0.86.0](https://img.shields.io/badge/-v0.86.0-6ABF4B) |                                   [![Image Size](https://img.shields.io/docker/image-size/andrianey/adguardhomedotdoh/latest?style=flat-square&logo=docker&logoColor=%23ffffff&label=%20)](https://hub.docker.com/layers/andrianey/adguardhomedotdoh/latest) |                                   Standard security level. Image running on Alpine Linux as root. Lightweight and stable. |
| `latest-wolfi` | ![v1.0.1](https://img.shields.io/badge/-v1.0.1-6ABF4B) | ![1.26.2](https://img.shields.io/badge/-1.26.2-0077CC) | ![v0.86.0](https://img.shields.io/badge/-v0.86.0-6ABF4B) |                              [![Image Size](https://img.shields.io/docker/image-size/andrianey/adguardhomedotdoh/latest-wolfi?style=flat-square&logo=docker&logoColor=%23ffffff&label=%20)](https://hub.docker.com/layers/andrianey/adguardhomedotdoh/latest-wolfi) |                              Enhanced security level. Built with [Wolfi](https://github.com/wolfi-dev) for a distroless image. |
| `hardened` | ![v1.1.0-a.33+9b0e2cc7](https://img.shields.io/badge/-v1.1.0--a.33%2B9b0e2cc7-6ABF4B) | ![1.26.2](https://img.shields.io/badge/-1.26.2-0077CC) | ![v0.86.0-19-gbc7deff](https://img.shields.io/badge/-v0.86.0--19--gbc7deff-6ABF4B) |                                                                                        [![Image Size](https://img.shields.io/docker/image-size/andrianey/adguardhomedotdoh/hardened?style=flat-square&logo=docker&logoColor=%23ffffff&label=%20)](https://hub.docker.com/layers/andrianey/adguardhomedotdoh/hardened) |                                                                                     High security level. **Non-Root execution** on Alpine Linux. Runs as `adguard` user with `libcap` capabilities built from source for fewer CVEs. |
| `hardened-wolfi` | ![v1.1.0-a.33+9b0e2cc7](https://img.shields.io/badge/-v1.1.0--a.33+9b0e2cc7-6ABF4B) | ![1.26.2](https://img.shields.io/badge/-1.26.2-0077CC) | ![v0.86.0-19-gbc7deff](https://img.shields.io/badge/-v0.86.0--19--gbc7deff-6ABF4B) |                                                                                                   [![Image Size](https://img.shields.io/docker/image-size/andrianey/adguardhomedotdoh/hardened-wolfi?style=flat-square&logo=docker&logoColor=%23ffffff&label=%20)](https://hub.docker.com/layers/andrianey/adguardhomedotdoh/hardened-wolfi) |                                                                                                 Maximum security level. Wolfi base + Non-Root execution built from source for fewer CVEs. |
<!-- VERSIONS_TABLE_END -->

---

## Quick Start (Hardened Images)

The `hardened` and `hardened-wolfi` images use a **Hybrid Setup Mode** unless you bind an existing AdGuardHome configuration.

1.  **First Run**: The container starts as **Root** to allow you to complete the AdGuard Home "Get Started" wizard (which requires root).
2.  **Setup**: Access `http://localhost:3000` and finish the setup.
3.  **Restart**: **You MUST restart the container** after setup.
4.  **Runtime**: On the second boot, it automatically drops privileges and runs as the **non-root `adguard` user**.

---
### Docker Compose

```yaml
services:
  adguardhome:
    # Choose your preferred tag: 'latest', 'latest-wolfi', 'hardened', or 'hardened-wolfi'
    image: andrianey/adguardhomedotdoh:latest
    container_name: adguardhome
    hostname: adguardhome
    restart: unless-stopped

    networks:
      adguard_net:
        ipv4_address: 172.172.0.2

    healthcheck: # Optional
      test: ["CMD", "nc", "-z", "-w1", "127.0.0.1", "53"]
      interval: 30s
      timeout: 5s
      retries: 3
      start_period: 15s

    environment:
      - TZ=Asia/Jakarta # Set your timezone
      # Optional: Custom DNS Proxy Settings
      # - DNSPROXY_UPSTREAM=tls://1.1.1.1 tls://1.0.0.1 https://1.1.1.1/dns-query https://1.0.0.1/dns-query # Custom Upstreams
      # - DNSPROXY_FLAGS=--upstream-mode=load_balance # Optional: dnsproxy flags (no cache flags - see README note)

    ports:
      # DNS
      - "53:53/tcp"
      - "53:53/udp"
      - "853:853/tcp"
      - "853:853/udp"
      # Web & DoH
      - "80:80/tcp"
      - "443:443/tcp"
      - "443:443/udp"
      - "3000:3000/tcp"
      # DHCP
      - "67:67/udp"
      - "68:68/udp"

    volumes:
      # Core AdGuard Home Data for persistent configuration
      - /opt/adguardhome/conf:/opt/adguardhome/conf
      - /opt/adguardhome/work:/opt/adguardhome/work
      # Mount custom SSL certificates to resolve over public address https://localhost/dns-query
      # - /opt/adguardhome/certs:/opt/certs

      # Optional: Custom Config Overrides
      # - /opt/adguardhome/unbound/unbound.conf:/etc/unbound/unbound.conf

networks:
  adguard_net:
    driver: bridge
    ipam:
      config:
        - subnet: 172.172.0.0/24
```

---

## Environment Variables

You can customize the `dnsproxy` configuration using environment variables in your `docker-compose.yml`:

| Variable | Default | Description |
| :--- | :--- | :--- |
| `DNSPROXY_UPSTREAM` | Cloudflare DoT/DoH | Space-separated list of upstream servers (e.g., `tls://1.1.1.1 https://1.1.1.1/dns-query`). |
| `DNSPROXY_FLAGS` | `--verbose` | Extra flags for dnsproxy (e.g., `--upstream-mode=load_balance`). Caching flags are **not** recommended - see the note below. |

> **Why no cache flags here?** This image already caches one layer up: Unbound runs with a
> Valkey-backed cache, and `dnsproxy` sits *below* Unbound, between it and the public DoT/DoH
> upstreams. A dnsproxy cache therefore only answers queries Unbound already missed - it adds
> a redundant layer, not a faster one.
>
> Two flags from older examples are actively harmful in this chain:
>
> - `--cache-min-ttl=600` floors every TTL at 10 minutes at the hop closest to the upstreams,
>   and Unbound then caches the inflated value. Failover records, dynamic DNS and ACME DNS-01
>   challenges can all be served stale for up to 10 minutes.
> - `--cache-optimistic` duplicates Unbound's own `serve-expired: yes`; stacked on the TTL
>   floor it only extends how long stale data wins.
>
> Also worth knowing: `--cache-size` is measured in **bytes**, not entries - the widely copied
> `4194304` is 4 MiB, not 4 GiB.
>
> If you deliberately disable Unbound, dnsproxy's cache becomes the only cache in the path.
> That is the one case where `--cache` makes sense.


---

## Internal Components
The image comes pre-configured with the following services running internally:

| Component | Internal Port | Description |
| :--- | :--- | :--- |
| **Unbound** | `127.0.0.1:5335` | Recursive resolver with DNSSEC validation + Valkey Cache. |
| **dnsproxy** | `127.0.0.1:8053` | Upstream DoH/DoT proxy (replaces Stubby/Cloudflared). |

## Configuration

### AdGuard Home Upstream DNS
The architecture is designed to chain requests:
`Client -> AdGuard Home -> Unbound -> Valkey Cache -> dnsproxy -> Configured upstreams (DoH, DoT, DoQ and DNSCrypt support)`

Configure **Settings -> DNS settings** with:

1.  **Upstream DNS servers**:
    ```
    127.0.0.1:5335
    ```


2.  **Verify**:
    *   Click "Test upstreams" to ensure connectivity.
    *   **Cache size**: You may set this to `0` in AdGuard Home to rely on Unbound's efficient caching paired with Valkey.

---

## Hardening features
The `hardened` tags implement best practices for container security:
*   **Non-Root User**: Runs as a dedicated `adguard` user (UID 1000).
*   **Capabilities**: Uses `libcap` to bind to privileged ports (53, 80) without full root access.
*   **Minimal Base**: Wolfi edition offers a software supply chain secure base image.
*   **Permission Fixer**: The entrypoint automatically corrects permissions on mounted volumes.

**Note**: Since the process runs as UID 1000, ensure your host volumes are writable by this user or let Docker automatically handle the ownership (which the entrypoint facilitates).
