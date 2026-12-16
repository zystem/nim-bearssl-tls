# The image in which ClusterFuzzLite builds the fuzz targets of fuzz/ (clang and libFuzzer come with
# it). Pinned by digest (the one of tag v1 on 2026-12-16). Nim 2.4.0 is copied from the owner's
# mirror ghcr.io/zystem/nim-upstream (github.com/zystem/nim-alpine), pinned by digest; the Debian
# (glibc) image is the one that runs on this builder, the Alpine one does not.
FROM ghcr.io/zystem/nim-upstream:2.4.0@sha256:90010b41fe07ef09c9f489062cf04e5b7cbbeeafb03d90058588deab46f2798c AS nim

FROM gcr.io/oss-fuzz-base/base-builder@sha256:5c9ca0aedf9137c79c36219a47904393c3a0dcfd9ac3ae0d6cefd47a69ce482b

COPY --from=nim /opt/nim /opt/nim
ENV PATH="/opt/nim/bin:${PATH}"
COPY . $SRC/nim-bearssl-tls
COPY .clusterfuzzlite/build.sh $SRC/build.sh
WORKDIR /src/nim-bearssl-tls
RUN ["nimble", "install", "-y", "--depsOnly"]
