# syntax=docker/dockerfile:1
FROM debian:trixie-slim AS builder

SHELL ["/bin/bash", "-o", "pipefail", "-c"]
ENV DEBIAN_FRONTEND=noninteractive

ARG DEBIAN_MIRROR=http://deb.debian.org/debian
ARG DEBIAN_SECURITY_MIRROR=http://deb.debian.org/debian-security

RUN sed -i \
        -e "s|http://deb.debian.org/debian-security|${DEBIAN_SECURITY_MIRROR}|g" \
        -e "s|http://deb.debian.org/debian|${DEBIAN_MIRROR}|g" \
        /etc/apt/sources.list.d/debian.sources \
    && apt-get update \
    && apt-get install -y --no-install-recommends \
        autoconf \
        automake \
        build-essential \
        ca-certificates \
        cmake \
        git \
        glslang-dev \
        libarchive-dev \
        libasound2-dev \
        libbluray-dev \
        libbrotli-dev \
        libbs2b-dev \
        libcurl4-gnutls-dev \
        libdav1d-dev \
        libdisplay-info-dev \
        libdrm-dev \
        libegl1-mesa-dev \
        libepoxy-dev \
        libfontconfig-dev \
        libfreetype6-dev \
        libfribidi-dev \
        libgbm-dev \
        libgl1-mesa-dev \
        libgnutls28-dev \
        libharfbuzz-dev \
        libjpeg-dev \
        liblcms2-dev \
        liblua5.2-dev \
        libmodplug-dev \
        libopenal-dev \
        libopencore-amrnb-dev \
        libopencore-amrwb-dev \
        libpipewire-0.3-dev \
        libpulse-dev \
        libqt6opengl6-dev \
        libsoxr-dev \
        libspeex-dev \
        libssh-dev \
        libtool \
        libuchardet-dev \
        libva-dev \
        libvo-amrwbenc-dev \
        libvpx-dev \
        libvulkan-dev \
        libwayland-dev \
        libx264-dev \
        libxkbcommon-dev \
        libxml2-dev \
        libxvidcore-dev \
        meson \
        nasm \
        ninja-build \
        pkgconf \
        python3 \
        python3-docutils \
        qt6-base-dev \
        qt6-declarative-dev \
        qt6-shadertools-dev \
        qt6-svg-dev \
        qt6-tools-dev \
        qt6-wayland \
        wayland-protocols \
        zlib1g-dev \
    && rm -rf /var/lib/apt/lists/*

COPY versions.env /tmp/versions.env
COPY --chmod=0755 scripts/install-mpv-build.sh /usr/local/bin/install-mpv-build.sh

RUN set -a \
    && source /tmp/versions.env \
    && set +a \
    && git clone "${MPV_BUILD_REPO}" /build/libmpv \
    && git -C /build/libmpv checkout "${MPV_BUILD_REF}" \
    && test "$(git -C /build/libmpv rev-parse HEAD)" = "${MPV_BUILD_REF}" \
    && install -d /build/libmpv/config \
    && printf '@%s\n' "${MPV_LIBASS_COMMIT}" > /build/libmpv/config/branch-libass \
    && MPV_BUILD_DIR=/build/libmpv \
        MPV_BUILD_MODE=release \
        MPV_TRACK="@${MPV_SOURCE_COMMIT}" \
        MPV_FFMPEG_TRACK="@${MPV_FFMPEG_COMMIT}" \
        MPV_LIBPLACEBO_TRACK="@${MPV_LIBPLACEBO_COMMIT}" \
        MPV_INSTALL_PREFIX=/opt/lzc-player/libmpv \
        /usr/local/bin/install-mpv-build.sh \
    && test "$(git -C /build/libmpv/mpv rev-parse HEAD)" = "${MPV_SOURCE_COMMIT}" \
    && test "$(git -C /build/libmpv/ffmpeg rev-parse HEAD)" = "${MPV_FFMPEG_COMMIT}" \
    && test "$(git -C /build/libmpv/libplacebo rev-parse HEAD)" = "${MPV_LIBPLACEBO_COMMIT}" \
    && test "$(git -C /build/libmpv/libass rev-parse HEAD)" = "${MPV_LIBASS_COMMIT}" \
    && for feature in ALSA EGL GL LUA PIPEWIRE VAAPI VAAPI_WAYLAND WAYLAND; do \
        grep -Fqx "#define HAVE_${feature} 1" /build/libmpv/mpv/build/config.h; \
    done

RUN set -eu \
    && sdk=/out/lzc-libmpv-linux-amd64 \
    && mpv_library="$(find /opt/lzc-player/libmpv -type f -name 'libmpv.so.*' -print -quit)" \
    && test -n "${mpv_library}" \
    && test -f /opt/lzc-player/libmpv/include/mpv/client.h \
    && readelf -d "${mpv_library}" > /tmp/libmpv-dynamic.txt \
    && readelf -h "${mpv_library}" > /tmp/libmpv-header.txt \
    && ldd "${mpv_library}" > /tmp/libmpv-ldd.txt \
    && grep -Fq 'Library soname: [libmpv.so.2]' /tmp/libmpv-dynamic.txt \
    && grep -Eq 'Machine:[[:space:]]+Advanced Micro Devices X86-64' /tmp/libmpv-header.txt \
    && ! grep -q 'not found' /tmp/libmpv-ldd.txt \
    && install -d "${sdk}" "${sdk}/metadata" "${sdk}/licenses" \
    && cp -a /opt/lzc-player/libmpv/include "${sdk}/" \
    && cp -a /opt/lzc-player/libmpv/lib "${sdk}/" \
    && cp /tmp/versions.env "${sdk}/metadata/build-lock.env" \
    && cp /build/libmpv/mpv_options "${sdk}/metadata/mpv-options.txt" \
    && cp /build/libmpv/ffmpeg_options "${sdk}/metadata/ffmpeg-options.txt" \
    && cp /build/libmpv/mpv/build/config.h "${sdk}/metadata/mpv-config.h" \
    && for component in mpv ffmpeg libplacebo libass; do \
        install -d "${sdk}/licenses/${component}"; \
        find "/build/libmpv/${component}" -maxdepth 1 -type f \
            \( -iname 'copying*' -o -iname 'copyright*' -o -iname 'license*' \) \
            -exec cp -t "${sdk}/licenses/${component}/" {} +; \
    done \
    && awk '$2 == "=>" && $3 ~ /^\// { print $3 }' /tmp/libmpv-ldd.txt \
        | sort -u > /tmp/libmpv-libraries.txt \
    && : > "${sdk}/metadata/runtime-packages.txt" \
    && while IFS= read -r library; do \
        owner="$(dpkg-query -S "$(readlink -f "${library}")" 2>/dev/null | head -n 1 || true)"; \
        if [[ -n "${owner}" ]]; then printf '%s\n' "${owner%%: /*}" >> "${sdk}/metadata/runtime-packages.txt"; fi; \
    done < /tmp/libmpv-libraries.txt \
    && sort -u -o "${sdk}/metadata/runtime-packages.txt" "${sdk}/metadata/runtime-packages.txt" \
    && test -s "${sdk}/metadata/runtime-packages.txt" \
    && test -s "${sdk}/licenses/mpv/LICENSE.GPL" \
    && test -s "${sdk}/licenses/ffmpeg/COPYING.GPLv3" \
    && (cd "$(dirname "${mpv_library}")" && sha256sum "$(basename "${mpv_library}")") \
        > "${sdk}/metadata/libmpv.sha256"

FROM scratch AS artifact
COPY --from=builder /out/ /
