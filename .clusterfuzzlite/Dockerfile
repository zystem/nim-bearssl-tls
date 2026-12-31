# The image in which ClusterFuzzLite builds the fuzz targets of fuzz/ (clang and libFuzzer come with
# it). Pinned by digest (the one of tag v1 on 2026-12-16). Nim 2.4.0 is copied from the owner's
# mirror ghcr.io/zystem/nim-upstream (github.com/zystem/nim-alpine), pinned by digest; the Debian
# (glibc) image is the one that runs on this builder, the Alpine one does not.
FROM ghcr.io/zystem/nim-upstream:2.4.4@sha256:b1a122dab489df93c0d16aaf3875933f756f8241e3e4932296d7727b26b0a127 AS nim

FROM gcr.io/oss-fuzz-base/base-builder@sha256:1adb339640ec21628528c1c83cb714059762cc8e678415aa6b0e8f2129b66501

COPY --from=nim /opt/nim /opt/nim
ENV PATH="/opt/nim/bin:${PATH}"
COPY . $SRC/nim-bearssl-tls
COPY .clusterfuzzlite/build.sh $SRC/build.sh
WORKDIR /src/nim-bearssl-tls
RUN ["nimble", "install", "-y", "--depsOnly"]
