# syntax=docker/dockerfile:1@sha256:4edf897a3ffa55b89f906fc8cc78afdb3f1834cc9c7083565e611a8a7d5fe99e
#
# Dockerizing base image for eXo Platform hosting offer with:
#
# - eXo Platform

# Build:    docker build -t exoplatform/exo-enterprise .
#
# Run:      docker run -ti --rm --name=exo -p 80:8080 exoplatform/exo-enterprise
#           docker run -d --name=exo -p 80:8080 exoplatform/exo-enterprise

# pinned by digest for reproducible builds. Refresh with:
#   docker buildx imagetools inspect azul/zulu-openjdk-alpine:25
ARG BASE_IMAGE=azul/zulu-openjdk-alpine:25@sha256:8bb5e5024819281004f2a9fe06d0f3560a16f8c2e440e2bb53bf3c3a4a5119f1

# Fetch & unpack the eXo Platform archive, kept in its own stage so
# build-only tools (unzip) never ship in the runtime image
FROM ${BASE_IMAGE} AS downloader

# Build Arguments and environment variables
ARG EXO_VERSION=8.0.0-M01
# this allow to specify an eXo Platform download url
ARG DOWNLOAD_URL
# this allow to specifiy a user to download a protected binary
ARG DOWNLOAD_USER
# Default base directory on the plf archive
ARG ARCHIVE_BASE_DIR=platform-${EXO_VERSION}
# Optional: expected sha256 of the downloaded archive, overriding the
# ${DOWNLOAD_URL}.sha256 sidecar published by downloads.exoplatform.org
# (auto-fetched and verified by default; a warning is printed only if
# neither is available, e.g. a custom mirror with no published checksum).
ARG EXO_ZIP_SHA256

RUN apk add --no-cache curl unzip ca-certificates

# Download eXo Platform.
# Credentials for a protected DOWNLOAD_URL can be supplied two ways:
#   - DOWNLOAD_USER (username only) + an interactive password prompt, as before
#   - a BuildKit secret "download_password" for non-interactive/CI builds:
#       docker build --secret id=download_password,src=./password.txt \
#         --build-arg DOWNLOAD_URL=... --build-arg DOWNLOAD_USER=... .
RUN --mount=type=secret,id=download_password,required=false set -e; \
  if [ -n "${DOWNLOAD_USER}" ]; then \
    if [ -s /run/secrets/download_password ]; then \
      PARAMS="-u ${DOWNLOAD_USER}:$(cat /run/secrets/download_password)"; \
    else \
      PARAMS="-u ${DOWNLOAD_USER}"; \
    fi; \
  fi && \
  if [ ! -n "${DOWNLOAD_URL}" ]; then \
  echo "Building an image with eXo Platform version : ${EXO_VERSION}"; \
  EXO_VERSION_SHORT=$(echo ${EXO_VERSION} | awk -F "\." '{ print $1"."$2}'); \
  DOWNLOAD_URL="https://downloads.exoplatform.org/public/releases/platform/${EXO_VERSION_SHORT}/${EXO_VERSION}/platform-${EXO_VERSION}.zip"; \
  fi && \
  curl ${PARAMS} -fsSL -o /tmp/eXo-Platform.zip ${DOWNLOAD_URL} && \
  if [ -z "${EXO_ZIP_SHA256}" ]; then \
    EXO_ZIP_SHA256=$(curl -fsSL "${DOWNLOAD_URL}.sha256" 2>/dev/null | awk '{print $1}'); \
  fi && \
  if [ -n "${EXO_ZIP_SHA256}" ]; then \
    echo "${EXO_ZIP_SHA256} /tmp/eXo-Platform.zip" | sha256sum -c - \
    || { echo "ERROR: the downloaded eXo Platform archive does not match its expected sha256 checksum !!"; exit 1; }; \
  else \
    echo "WARNING: no sha256 checksum available (none provided via EXO_ZIP_SHA256 and none published at ${DOWNLOAD_URL}.sha256), skipping integrity verification"; \
  fi && \
  unzip -q /tmp/eXo-Platform.zip -d /tmp/exo-extracted && \
  mv /tmp/exo-extracted/${ARCHIVE_BASE_DIR} /tmp/exo-app && \
  rm -rf /tmp/eXo-Platform.zip /tmp/exo-extracted

# Runtime image
FROM ${BASE_IMAGE}

ARG YQ_VERSION=v4.55.1
# set by the release process
ARG EXO_VERSION=8.0.0-M01
# allow to override the list of addons to package by default
ARG ADDONS="exo-jdbc-driver-mysql:2.3.1 exo-jdbc-driver-postgresql:2.5.6"
# OCI image metadata, e.g.: --build-arg VCS_REF=$(git rev-parse --short HEAD) --build-arg BUILD_DATE=$(date -u +%Y-%m-%dT%H:%M:%SZ)
ARG VCS_REF
ARG BUILD_DATE

LABEL org.opencontainers.image.authors="eXo Platform <docker@exoplatform.com>" \
      org.opencontainers.image.title="eXo Platform Enterprise" \
      org.opencontainers.image.description="Docker image for eXo Platform Enterprise Edition" \
      org.opencontainers.image.vendor="eXo Platform" \
      org.opencontainers.image.source="https://github.com/exo-docker/exo-enterprise" \
      org.opencontainers.image.version="${EXO_VERSION}" \
      org.opencontainers.image.revision="${VCS_REF}" \
      org.opencontainers.image.created="${BUILD_DATE}"

ENV EXO_APP_DIR=/opt/exo \
    EXO_CONF_DIR=/etc/exo \
    EXO_CODEC_DIR=/etc/exo/codec \
    EXO_DATA_DIR=/srv/exo \
    EXO_SHARED_DATA_DIR=/srv/exo/shared \
    EXO_LOG_DIR=/var/log/exo \
    EXO_TMP_DIR=/tmp/exo-tmp \
    EXO_USER=exo \
    EXO_GROUP=exo

# add our user and group first to make sure their IDs get assigned consistently, regardless of whatever dependencies get added
# (we use 999 as uid like in official Docker images)
# gid 999 is already taken on Alpine
RUN sed -i "s/999/99/" /etc/group
RUN addgroup -g 999 ${EXO_USER}
RUN adduser -u 999 -G ${EXO_USER} -s /bin/bash --disabled-password ${EXO_USER}

# Install the needed packages
RUN apk update && \
  apk upgrade && \
  apk add --no-cache xmlstarlet jq bash curl tini ffmpeg && \
  apk --no-cache add msttcorefonts-installer fontconfig && \
  update-ms-fonts &&  fc-cache -f

# Download yq with architecture detection and checksum verification
RUN YQ_ARCH=$(apk --print-arch) && \
    case "$YQ_ARCH" in x86_64) YQ_ARCH="amd64" ;; aarch64) YQ_ARCH="arm64" ;; esac && \
    if [ "$YQ_ARCH" = "amd64" ]; then \
        YQ_SHA256="6e92be74575f4a03255b0aff9f7fcba37071a26c955387d4f62ca21ed4e190e9"; \
    elif [ "$YQ_ARCH" = "arm64" ]; then \
        YQ_SHA256="69d0349df0e6b6bcedc7261d4672c09169505fbbbce277e4a20dcec8ee7580e9"; \
    else \
        echo "Unsupported architecture: $YQ_ARCH"; exit 1; \
    fi && \
    curl -fsSL -o /usr/bin/yq "https://github.com/mikefarah/yq/releases/download/${YQ_VERSION}/yq_linux_${YQ_ARCH}" && \
    echo "${YQ_SHA256} /usr/bin/yq" | sha256sum -c - \
    || { \
    echo "ERROR: the [/usr/bin/yq] binary downloaded from a github release was modified while it should not !!"; \
    exit 1; \
    } && \
    chmod a+x /usr/bin/yq

# Create needed directories
RUN install -d -o ${EXO_USER} -g ${EXO_GROUP} \
    ${EXO_DATA_DIR} ${EXO_SHARED_DATA_DIR} ${EXO_TMP_DIR} ${EXO_LOG_DIR}

# Install eXo Platform (built in the "downloader" stage above)
COPY --from=downloader --chown=${EXO_USER}:${EXO_GROUP} /tmp/exo-app ${EXO_APP_DIR}
RUN ln -s ${EXO_APP_DIR}/gatein/conf ${EXO_CONF_DIR} && \
  mkdir -p ${EXO_CODEC_DIR} && chown ${EXO_USER}:${EXO_GROUP} ${EXO_CODEC_DIR} && \
  rm -rf ${EXO_APP_DIR}/logs && ln -s ${EXO_LOG_DIR} ${EXO_APP_DIR}/logs

# Add wait-for
RUN curl -fsSL -o /usr/bin/wait-for https://raw.githubusercontent.com/eficode/wait-for/v2.2.4/wait-for && \
    echo "206a8f9b2177703fc5aa924d85ad6c72e82413e2d09635b4c9c82a1b65b5b3d5  /usr/bin/wait-for" | sha256sum -c - && \
    chmod a+x /usr/bin/wait-for

# Install Docker customization file
COPY --chown=${EXO_USER}:${EXO_GROUP} --chmod=755 bin/setenv-docker-customize.sh ${EXO_APP_DIR}/bin/setenv-docker-customize.sh
RUN sed -i '/# Load custom settings/i \
  \# Load custom settings for docker environment\n\
  [ -r "$CATALINA_BASE/bin/setenv-docker-customize.sh" ] \
  && . "$CATALINA_BASE/bin/setenv-docker-customize.sh" \
  || echo "No Docker eXo Platform customization file : $CATALINA_BASE/bin/setenv-docker-customize.sh"\n\
  ' ${EXO_APP_DIR}/bin/setenv.sh && \
  grep 'setenv-docker-customize.sh' ${EXO_APP_DIR}/bin/setenv.sh

USER ${EXO_USER}

RUN for a in ${ADDONS}; do \
      echo "Installing addon $a"; \
      /opt/exo/addon install $a || { echo "ERROR: failed to install addon $a"; exit 1; }; \
    done

WORKDIR ${EXO_LOG_DIR}
ENTRYPOINT ["/sbin/tini", "--"]
# Health Check
HEALTHCHECK --interval=30s --timeout=5s --start-period=300s --retries=3 \
  CMD curl --fail --silent --show-error http://localhost:8080/healthcheck || exit 1
CMD [ "/opt/exo/start_eXo.sh" ]
