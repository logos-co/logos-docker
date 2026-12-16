FROM ubuntu:24.04
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl netcat-openbsd && rm -rf /var/lib/apt/lists/*

ARG LOGOSCTL_VERSION=0.3.2
ARG TARGETARCH
RUN case "${TARGETARCH:-$(dpkg --print-architecture)}" in \
        amd64) arch=x86_64 ;; \
        arm64) arch=aarch64 ;; \
        *) echo "unsupported architecture: ${TARGETARCH}" >&2; exit 1 ;; \
    esac \
    && mkdir -p /app && cd /app \
    && curl -fsSL "https://github.com/logos-co/logos-logoscore-cli/releases/download/${LOGOSCTL_VERSION}/logosctl-${arch}-linux.tar.gz" | tar -xz \
    && "./logosctl-${arch}.AppImage" --appimage-extract > /dev/null \
    && mv squashfs-root logosctl \
    && rm "logosctl-${arch}.AppImage"
RUN ln -s /app/logosctl/AppRun /usr/local/bin/logosctl

RUN mkdir -p /var/lib/logos/blockchain /var/lib/logos/persistence /conf \
    && usermod -u 10000 ubuntu && groupmod -g 10000 ubuntu \
    && chown -R ubuntu:ubuntu /var/lib/logos /home/ubuntu /conf

USER ubuntu
WORKDIR /home/ubuntu

ENV LANG=C.UTF-8 LOGOSCTL_CONFIG_DIR=/var/lib/logos
COPY --chown=ubuntu:ubuntu config.yaml /tmp/config.yaml
COPY --chown=ubuntu:ubuntu storage/storage_config.json /conf/storage_config.json
RUN logosctl daemon config set /tmp/config.yaml && rm /tmp/config.yaml

ARG DELIVERY_VERSION=0.4.2
ARG STORAGE_VERSION=3.2.0
ARG BLOCKCHAIN_VERSION=0.2.4
ARG OPENMETRICS_VERSION=0.1.3
ARG RLN_VERSION
ARG RLN_MODULE_VERSION
ARG RLN_LEZ_MODULE_VERSION
ARG MEMBERSHIP_ALLOCATION_CLIENT_VERSION
ARG LIBP2P_VERSION

ARG MODULES_REPO=https://raw.githubusercontent.com/logos-co/logos-modules-release/refs/heads/main/logos-repo.json

RUN { [ -z "${RLN_VERSION}" ] || [ -z "${RLN_MODULE_VERSION}" ] || { echo "Set RLN_VERSION or RLN_MODULE_VERSION, not both" >&2; exit 1; }; } \
    && logosctl daemon start --detach \
    && { logosctl catalog ls | grep -qF "\"url\":\"${MODULES_REPO}\"" || logosctl catalog add "${MODULES_REPO}"; } \
    && for url in $(logosctl catalog ls | grep -o '"url":"[^"]*"' | cut -d'"' -f4); do \
        [ "${url}" = "${MODULES_REPO}" ] || logosctl catalog disable "${url}"; \
    done \
    && { [ -z "${DELIVERY_VERSION}" ] || logosctl install delivery_module --version "${DELIVERY_VERSION}" -y; } \
    && { [ -z "${STORAGE_VERSION}" ] || logosctl install storage_module --version "${STORAGE_VERSION}" -y; } \
    && { [ -z "${BLOCKCHAIN_VERSION}" ] || logosctl install blockchain_module --version "${BLOCKCHAIN_VERSION}" -y; } \
    && { [ -z "${OPENMETRICS_VERSION}" ] || logosctl install openmetrics --version "${OPENMETRICS_VERSION}" -y; } \
    && { [ -z "${RLN_VERSION}" ] || logosctl install liblogos_rln_module --version "${RLN_VERSION}" -y; } \
    && { [ -z "${RLN_MODULE_VERSION}" ] || { \
        { [ -z "${RLN_LEZ_MODULE_VERSION}" ] || logosctl install rln_lez_module --version "${RLN_LEZ_MODULE_VERSION}" -y; } \
        && { [ -z "${MEMBERSHIP_ALLOCATION_CLIENT_VERSION}" ] || logosctl install membership_allocation_client_module --version "${MEMBERSHIP_ALLOCATION_CLIENT_VERSION}" -y; } \
        && logosctl install rln_module --version "${RLN_MODULE_VERSION}" -y; \
    }; } \
    && { [ -z "${LIBP2P_VERSION}" ] || logosctl install libp2p_module --version "${LIBP2P_VERSION}" -y; } \
    && logosctl package ls \
    && logosctl daemon stop \
    && while logosctl status > /dev/null 2>&1; do sleep 1; done \
    && rm -rf /var/lib/logos/logs/*

CMD ["logosctl", "daemon", "start"]
