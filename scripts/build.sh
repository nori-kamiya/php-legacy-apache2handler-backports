#!/usr/bin/env bash
# Build mod_php for PHP 8.1 / 8.0 / 7.4 / 5.6 with the GHSA-6mvj-rw88-vq2q and
# GHSA-q3c8-9r63-7m6r backport patch applied.
#
# Usage:
#   scripts/build.sh <8.1|8.0|7.4|5.6> [extra ./configure options...]
#
# Environment:
#   WORKDIR  where php-src is cloned (default: ./work)
#   APXS     path to apxs (default: apxs found in PATH)
#   JOBS     parallel make jobs (default: number of CPUs)
#   ASAN     set to 1 to build with AddressSanitizer, for testing only
#            (scripts/test.sh detects such a module and preloads the runtime)
#
# The default configure options only build the Apache module with a minimal
# set of extensions. Pass the configure options you use in production as the
# extra arguments, for example:
#   scripts/build.sh 7.4 --with-mysqli --with-pdo-mysql --enable-mbstring

set -euo pipefail

VERSION=${1:-}
shift || true

case "$VERSION" in
  8.1) BASE_COMMIT=1d7dec178a094e6e75b229ce22754045f8c6070a ;;
  8.0) BASE_COMMIT=82f8f31b16a035c1b67cc253e79f7cc288f4cc20 ;;
  7.4) BASE_COMMIT=712e60f9edfd03f0960fc4fc3c2c375f42b90aa2 ;;
  5.6) BASE_COMMIT=05fb10165081cb4fb55a9943b44cab62c627db7a ;;
  *) echo "usage: $0 <8.1|8.0|7.4|5.6> [configure options...]" >&2; exit 2 ;;
esac

if [ "$VERSION" = 5.6 ]; then
  # No PHP2Shell backport branch was published for 5.6; use the final PHP-5.6 branch.
  BASE_BRANCH="PHP-5.6"
else
  BASE_BRANCH="PHP-${VERSION}-CVE-2026-109618-109619"
fi
REPO_DIR=$(cd "$(dirname "$0")/.." && pwd)
PATCH="$REPO_DIR/patches/php-${VERSION}-apache2handler-GHSA-6mvj-q3c8-backport.patch"
WORKDIR=${WORKDIR:-$PWD/work}
SRC="$WORKDIR/php-src-$VERSION"
APXS=${APXS:-$(command -v apxs || command -v apxs2 || true)}
JOBS=${JOBS:-$(nproc 2>/dev/null || echo 2)}

if [ "${ASAN:-0}" = 1 ]; then
  export CFLAGS="${CFLAGS:-} -fsanitize=address -fno-omit-frame-pointer -g -O1"
  export LDFLAGS="${LDFLAGS:-} -fsanitize=address"
  # configure runs test programs; leak reports would make its checks fail.
  export ASAN_OPTIONS=detect_leaks=0
fi

if [ -z "$APXS" ]; then
  echo "apxs not found. Install the Apache development package (apache2-dev / httpd-devel) or set APXS." >&2
  exit 1
fi

mkdir -p "$WORKDIR"

if [ ! -d "$SRC/.git" ]; then
  echo "==> Cloning php-src $BASE_BRANCH"
  git clone --depth 1 --branch "$BASE_BRANCH" https://github.com/php/php-src.git "$SRC"
fi

cd "$SRC"
if [ "$(git rev-parse HEAD)" != "$BASE_COMMIT" ]; then
  echo "warning: $BASE_BRANCH is at $(git rev-parse --short HEAD), the patch was made against ${BASE_COMMIT:0:10}" >&2
fi

if git apply --reverse --check "$PATCH" 2>/dev/null; then
  echo "==> Patch already applied"
else
  echo "==> Applying $(basename "$PATCH")"
  git apply --check "$PATCH"
  git apply "$PATCH"
fi

echo "==> buildconf"
./buildconf --force

echo "==> configure"
if [ "$#" -gt 0 ]; then
  ./configure --with-apxs2="$APXS" "$@"
else
  ./configure --with-apxs2="$APXS" \
    --disable-all --disable-cgi --disable-phpdbg --without-pear --enable-session
fi

echo "==> make -j$JOBS"
make -j"$JOBS"

echo
echo "Built module:"
ls -l libs/libphp*.so
