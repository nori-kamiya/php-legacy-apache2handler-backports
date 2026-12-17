#!/usr/bin/env bash
# Run the upstream apache2handler test suite (added in PHP 8.2.37) against a
# built mod_php. The tests start a private Apache instance on a local port.
#
# Usage:
#   scripts/test.sh <8.1|8.0|7.4> <path/to/libphp.so>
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
  echo "usage: $0 <8.1|8.0|7.4> <path/to/libphp.so>" >&2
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

# PHP 7 registers its Apache module as php7_module, PHP 8 as php_module.
if [ "$VERSION" = 7.4 ]; then
  sed -i 's/LoadModule php_module /LoadModule php7_module /' "$TESTS/sapi/apache2handler/tests/tester.inc"
else
  sed -i 's/LoadModule php7_module /LoadModule php_module /' "$TESTS/sapi/apache2handler/tests/tester.inc"
fi

cd "$TESTS"
TEST_PHP_EXECUTABLE="$PHP_CLI" TEST_APACHE_MODULE="$MODULE" NO_INTERACTION=1 \
  "$PHP_CLI" run-tests.php -q -p "$PHP_CLI" sapi/apache2handler/tests
