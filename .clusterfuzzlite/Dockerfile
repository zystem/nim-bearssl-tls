# The image in which ClusterFuzzLite builds the fuzz targets of fuzz/ (clang and libFuzzer come with
# it). Pinned by digest (the one of tag v1 on 2026-12-16).
FROM gcr.io/oss-fuzz-base/base-builder@sha256:5c9ca0aedf9137c79c36219a47904393c3a0dcfd9ac3ae0d6cefd47a69ce482b

COPY . $SRC/nim-bearssl-tls
COPY .clusterfuzzlite/build.sh $SRC/build.sh
RUN ["python3", "-I", "/src/nim-bearssl-tls/tools/install_nim_x64.py", "/opt"]
ENV PATH="/opt/nim-2.4.0/bin:${PATH}"
WORKDIR /src/nim-bearssl-tls
RUN ["nimble", "install", "-y", "--depsOnly"]
