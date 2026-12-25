# The image in which ClusterFuzzLite builds the fuzz targets of fuzz/ (clang and libFuzzer come with
# it). Pinned by digest (the one of tag v1 on 2026-12-16). Nim 2.4.0 is copied from the owner's
# mirror ghcr.io/zystem/nim-upstream (github.com/zystem/nim-alpine), pinned by digest; the Debian
# (glibc) image is the one that runs on this builder, the Alpine one does not.
FROM ghcr.io/zystem/nim-upstream:2.4.0@sha256:90010b41fe07ef09c9f489062cf04e5b7cbbeeafb03d90058588deab46f2798c AS nim

FROM gcr.io/oss-fuzz-base/base-builder@sha256:5c463d1f7beda285e90e62c08ac47735c4ac5032b566da2050c11e7bde28c00d

COPY --from=nim /opt/nim /opt/nim
ENV PATH="/opt/nim/bin:${PATH}"
COPY . $SRC/nim-bearssl-tls
COPY .clusterfuzzlite/build.sh $SRC/build.sh
WORKDIR /src/nim-bearssl-tls
RUN ["nimble", "install", "-y", "--depsOnly"]
