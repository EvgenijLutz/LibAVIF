#!/bin/bash
# dav1d 1.5.5 and libyuv 1768 are in dependencies/. The default build also
# uses libaom, which build-apple.sh downloads if missing.
# The libyuv subset came from third_party/libyuv at AOM commit
# f47a51677719171058e72b8e4336700abfa8bc79. See libyuv-1768/README.libaom.
# Optional: run this script to fetch libavif 1.4.2's preferred standalone libyuv.
set -eu
cd "$(dirname "$0")"
git clone https://chromium.googlesource.com/libyuv/libyuv dependencies/libyuv
git -C dependencies/libyuv checkout 644251f252a84bf8ce91ff0aca86a9b16b069ab8
