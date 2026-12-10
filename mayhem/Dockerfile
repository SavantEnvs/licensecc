# syntax=docker/dockerfile:1.7
#
# Commit image for licensecc (open-license-manager). Built on the org C/C++ base.
#   DOCKER_BUILDKIT=1 docker build -f mayhem/Dockerfile --build-arg COMMIT=$(git rev-parse HEAD) -t licensecc .
FROM ghcr.io/savantenvs/base:20261023

ARG COMMIT
ARG REPO_URL
ARG SOURCE_DATE_EPOCH
ARG SANITIZER_FLAGS
ARG COVERAGE_FLAGS=
ARG MAYHEM_JOBS=

# Boost is needed by lccgen (the license/key generator), by the upstream test suite and by lccinspector;
# OpenSSL (libcrypto) by the library itself.
USER root
RUN [ -n "$SOURCE_DATE_EPOCH" ] && repro-sources-list.sh || true ; \
    apt-get update && apt-get install -yq --no-install-recommends \
        libssl-dev zlib1g-dev libzstd-dev \
        libboost-date-time-dev libboost-filesystem-dev libboost-program-options-dev \
        libboost-test-dev libboost-system-dev \
 && rm -rf /var/lib/apt/lists/*

# lccgen comes from upstream's extern/license-generator submodule, which upstream's CMake would fetch with
# `git submodule update` (network). Its source, at the commit the submodule pins, is cached here and
# build.sh adds it as the same CMake subdirectory (mayhem/cmake/lccgen-subproject.cmake; SPEC §6.2 item 19).
ARG LCCGEN_COMMIT=35595f02deda3244917764f07207b40096d5f096
ARG LCCGEN_SHA256=5b9489ca31f4bda6067fedc8169666fe5e9a03eab0ebb4218ca2adf0fceadd80
RUN d=/opt/toolchains/deps/lcc-license-generator-35595f0 && mkdir -p "$d/src" \
 && curl -fsSL -o /tmp/dep.tgz \
      https://codeload.github.com/open-license-manager/lcc-license-generator/tar.gz/${LCCGEN_COMMIT} \
 && echo "${LCCGEN_SHA256}  /tmp/dep.tgz" | sha256sum -c - \
 && tar -xzf /tmp/dep.tgz --strip-components=1 -C "$d/src" \
 && rm -f /tmp/dep.tgz && chmod -R a+rX,go-w "$d" && test -f "$d/src/CMakeLists.txt"

USER mayhem
WORKDIR /mayhem
COPY --chown=2000:2000 . /mayhem

RUN if [ -x /opt/mayhem/ccache/prefill ]; then /opt/mayhem/ccache/prefill bash mayhem/build.sh; \
    else bash mayhem/build.sh; fi

RUN if [ -f mayhem/test.sh ]; then bash mayhem/test.sh; else echo "no mayhem/test.sh — repo ships no functional tests"; fi

LABEL org.opencontainers.image.source="${REPO_URL}" \
      org.opencontainers.image.revision="${COMMIT}" \
      rlenv.tier="commit" \
      rlenv.source_date_epoch="${SOURCE_DATE_EPOCH}" \
      rlenv.user="mayhem"

USER mayhem
WORKDIR /mayhem
