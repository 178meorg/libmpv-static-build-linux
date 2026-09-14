# lzc-libmpv-linux

为 LazyCat TV/Sway 运行环境构建固定版本的 Linux `libmpv` SDK。构建环境、依赖、源码版本和编译
选项与 `player-feature/tv-runtime/image/Dockerfile` 当前使用的私有 libmpv 保持一致。

## 产物

每次 GitHub Actions 构建会生成：

```text
lzc-libmpv-linux-amd64-<version>.tar.zst
lzc-libmpv-linux-amd64-<version>.tar.zst.sha256
```

压缩包内容：

```text
lzc-libmpv-linux-amd64/
├── include/
├── lib/
├── licenses/
└── metadata/
    ├── build-lock.env
    ├── ffmpeg-options.txt
    ├── libmpv.sha256
    ├── mpv-config.h
    ├── mpv-options.txt
    └── runtime-packages.txt
```

推送普通 commit 会生成 Actions artifact；推送 `v*` tag 会同时创建 GitHub Release：

```bash
git tag v2026.09.14-1
git push origin main v2026.09.14-1
```

## 本地构建

需要 Docker Buildx 和 `zstd`：

```bash
./scripts/build-release.sh dev
(cd dist && sha256sum -c lzc-libmpv-linux-amd64-dev.tar.zst.sha256)
```

产物写入 `dist/`，构建过程不会把 mpv 源码或中间文件写入工作区。

## 在 Sway 镜像中使用

固定 Release tag 和 SHA-256，不要下载 `latest`：

```dockerfile
ARG LIBMPV_VERSION=v2026.09.14-1
ARG LIBMPV_SHA256=<sha256>

RUN curl -fL --retry 3 \
        -o /tmp/libmpv.tar.zst \
        "https://github.com/<owner>/lzc-libmpv-linux/releases/download/${LIBMPV_VERSION}/lzc-libmpv-linux-amd64-${LIBMPV_VERSION}.tar.zst" \
    && echo "${LIBMPV_SHA256}  /tmp/libmpv.tar.zst" | sha256sum -c - \
    && install -d /opt/lzc-player/libmpv \
    && tar --zstd --strip-components=1 -xf /tmp/libmpv.tar.zst -C /opt/lzc-player/libmpv \
    && rm /tmp/libmpv.tar.zst
```

`metadata/runtime-packages.txt` 是 Debian trixie 环境中通过 `ldd` 和 `dpkg-query` 得出的动态运行时
依赖，可供 Sway 最终镜像安装依赖时使用。

## 版本更新

源码版本只在 [`versions.env`](versions.env) 中维护。修改版本后必须重新构建并发布新 tag，不要覆盖
既有 Release 资产。

## 分发注意事项

当前 FFmpeg 配置启用了 GPL、x264 和 xvid。压缩包会附带各上游项目仓库顶层的许可证文件；公开
分发二进制前，仍需确认 mpv、FFmpeg 及其依赖的许可证义务，并按适用许可证提供对应源码。这个仓库
记录了精确源码 commit 和构建选项，但这些记录本身不一定构成完整的许可证合规方案。
