#!/usr/bin/env bash
# Run the upstream apache2handler test suite (added in PHP 8.2.37) against a
# built mod_php. The tests start a private Apache instance on a local port.
#
# Usage:
#   scripts/test.sh <8.1|8.0|7.4|5.6> <path/to/libphp.so>
#
# Requirements:
#   - an Apache httpd binary (apache2 / httpd) and its modules
#   - a PHP 8.x CLI to run run-tests.php (it does not have to match the module)
#   - run as a non-root user (the tests skip themselves as root)
#
# Environment:
#   PHP_CLI   PHP CLI used for run-tests.php (default: php in PATH)
#   WORKDIR   where the tests are unpacked (default: ./work)

set -euo pipefail

VERSION=${1:-}
MODULE=${2:-}
if [ -z "$VERSION" ] || [ -z "$MODULE" ]; then
  echo "usage: $0 <8.1|8.0|7.4|5.6> <path/to/libphp.so>" >&2
  exit 2
fi
MODULE=$(cd "$(dirname "$MODULE")" && pwd)/$(basename "$MODULE")

PHP_CLI=${PHP_CLI:-$(command -v php)}
WORKDIR=${WORKDIR:-$PWD/work}
TESTS="$WORKDIR/upstream-tests"

if [ "$(id -u)" = 0 ]; then
  echo "Run this as a non-root user: the upstream tests refuse to run as root." >&2
  exit 1
fi

if [ ! -f "$TESTS/run-tests.php" ]; then
  echo "==> Fetching run-tests.php and sapi/apache2handler/tests from php-8.2.37"
  rm -rf "$TESTS.tmp"
  git clone --quiet --depth 1 --branch php-8.2.37 --filter=blob:none --sparse \
    https://github.com/php/php-src.git "$TESTS.tmp"
  git -C "$TESTS.tmp" sparse-checkout set sapi/apache2handler/tests
  mkdir -p "$TESTS"
  cp "$TESTS.tmp/run-tests.php" "$TESTS/"
  mkdir -p "$TESTS/sapi/apache2handler"
  cp -r "$TESTS.tmp/sapi/apache2handler/tests" "$TESTS/sapi/apache2handler/"
  rm -rf "$TESTS.tmp"
fi

TESTER="$TESTS/sapi/apache2handler/tests/tester.inc"
# PHP 5 registers its Apache module as php5_module, PHP 7 as php7_module, PHP 8 as php_module.
case "$VERSION" in
  5.6) MODULE_NAME=php5_module ;;
  7.4) MODULE_NAME=php7_module ;;
  *)   MODULE_NAME=php_module ;;
esac
sed -i -E "s/LoadModule php[57]?_module /LoadModule $MODULE_NAME /" "$TESTER"

# virtual-fatal-error.phpt serves a script that uses the PHP 7 "??" operator.
# Rewrite it with isset() so that the same test also runs on PHP 5.6.
sed -i "s/(\\\\\$_GET\['include'\] ?? 'fatal')/(isset(\\\\\$_GET['include']) ? \\\\\$_GET['include'] : 'fatal')/" \
  "$TESTS/sapi/apache2handler/tests/virtual-fatal-error.phpt"

# Extra tests of this repository (PHP 5.6 compatible) run together with the upstream ones.
REPO_DIR=$(cd "$(dirname "$0")/.." && pwd)
cp "$REPO_DIR"/tests/*.phpt "$TESTS/sapi/apache2handler/tests/"

# A module built with AddressSanitizer needs its runtime preloaded into httpd.
# The upstream harness finds it only when the PHP CLI is built with ASan too,
# so look it up from the module itself.
# (No grep -q / awk exit here: with pipefail, closing the pipe early fails the pipeline.)
if [ -z "${TEST_APACHE_PRELOAD:-}" ] && nm -D --undefined-only "$MODULE" 2>/dev/null | grep ' U __asan_' > /dev/null; then
  TEST_APACHE_PRELOAD=$(ldd "$MODULE" | awk '/libasan\.so/ && !found {print $3; found = 1}')
  if [ -z "$TEST_APACHE_PRELOAD" ]; then
    # libtool usually links the module without the runtime: use the compiler's one.
    TEST_APACHE_PRELOAD=$(readlink -f "$(${CC:-cc} -print-file-name=libasan.so)")
  fi
  if [ ! -f "$TEST_APACHE_PRELOAD" ]; then
    echo "The module is built with AddressSanitizer, but its runtime was not found. Set TEST_APACHE_PRELOAD." >&2
    exit 1
  fi
  export TEST_APACHE_PRELOAD
  # Let ASan see the allocations instead of the Zend memory manager.
  export USE_ZEND_ALLOC=0
  echo "==> AddressSanitizer build: preloading $TEST_APACHE_PRELOAD"
fi

cd "$TESTS"
TEST_PHP_EXECUTABLE="$PHP_CLI" TEST_APACHE_MODULE="$MODULE" NO_INTERACTION=1 \
  "$PHP_CLI" run-tests.php -q -p "$PHP_CLI" sapi/apache2handler/tests
