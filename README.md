# php-legacy-apache2handler-backports

サポートが終了した PHP 8.1 / 8.0 / 7.4 / 5.6 の Apache モジュール（mod_php、apache2handler SAPI）に、
2026年12月17日の PHP セキュリティリリースで直った次の2件の修正を移植した**非公式**のパッチです。

| CVE | GHSA | 内容 | 深刻度 |
|---|---|---|---|
| CVE-2026-151113 | [GHSA-6mvj-rw88-vq2q](https://github.com/php/php-src/security/advisories/GHSA-6mvj-rw88-vq2q) | Apache の内部リダイレクト（PHP で処理する ErrorDocument など）による use-after-free | Critical (CVSS v4 9.2) |
| CVE-2026-150630 | [GHSA-q3c8-9r63-7m6r](https://github.com/php/php-src/security/advisories/GHSA-q3c8-9r63-7m6r) | `virtual()` や SSI で include したスクリプトが中断されたあとのメモリ破損 | Critical (CVSS v4 9.2) |

> [!WARNING]
> PHP 本家（The PHP Group）が出したものではありません。無保証です。
> 可能な限り、サポート中のバージョン（8.2.37 / 8.3.38 / 8.4.29 / 8.5.14 / 8.6.1 以降）へ移行するか、
> PHP-FPM に切り替えてください。どちらのアドバイザリも PHP-FPM と PHP-CGI は影響を受けないとしています。
> このパッチは移行までのつなぎとして使うことを想定しています。

## 対象

| PHP | パッチ | 当てる元のソース |
|---|---|---|
| 8.1 | [`patches/php-8.1-apache2handler-GHSA-6mvj-q3c8-backport.patch`](patches/php-8.1-apache2handler-GHSA-6mvj-q3c8-backport.patch) | `PHP-8.1-CVE-2026-109618-109619`（`1d7dec178a`） |
| 8.0 | [`patches/php-8.0-apache2handler-GHSA-6mvj-q3c8-backport.patch`](patches/php-8.0-apache2handler-GHSA-6mvj-q3c8-backport.patch) | `PHP-8.0-CVE-2026-109618-109619`（`82f8f31b16`） |
| 7.4 | [`patches/php-7.4-apache2handler-GHSA-6mvj-q3c8-backport.patch`](patches/php-7.4-apache2handler-GHSA-6mvj-q3c8-backport.patch) | `PHP-7.4-CVE-2026-109618-109619`（`712e60f9ed`） |
| 5.6 | [`patches/php-5.6-apache2handler-GHSA-6mvj-q3c8-backport.patch`](patches/php-5.6-apache2handler-GHSA-6mvj-q3c8-backport.patch) | `PHP-5.6`（`05fb101650`、5.6系の最終ブランチ） |

8.1 / 8.0 / 7.4 で当てる元は、2026年10月に PHP セキュリティチームが PHP2Shell（CVE-2026-109618 / 109619）向けに公開した、
最小限のバックポートのブランチです。5.6 向けにはそのブランチがないため、5.6 系の最終ブランチ `PHP-5.6` を元にしています
（PHP2Shell の修正は含まれていません）。10月の修正を含まないソースに当てると、衝突したり動かなかったりする可能性があります。
ディストリビューションやベンダーが独自のパッチを当てたソースでも同様です。

PHP 5.5 以前は対象外です。
動作を確認したのは Linux と Apache 2.4 です。パッチが使う Apache の API は 2.2 にもありますが、2.2 では試していません。
5.6 向けのパッチは `<stdbool.h>` と `static inline` を使うため、PHP 5.6 の Windows 版のビルドに使われていた古い MSVC ではコンパイルできません。

### パッチの作り方

PHP-8.2 ブランチの次の3コミットのうち、テスト以外のソースの変更を各ブランチに当て、衝突を手で解消しました。

- [`395bba1d1d`](https://github.com/php/php-src/commit/395bba1d1dd7827ea24c022bda9031b6ea362c48) Add apache2handler test framework（テストだけなのでパッチには含まない）
- [`0c69d11206`](https://github.com/php/php-src/commit/0c69d11206801343dab346d883829a9971ed8aee) Fix GHSA-6mvj-rw88-vq2q: defer Apache ErrorDocument reentry
- [`281b94760a`](https://github.com/php/php-src/commit/281b94760aea8cb68a7f4b0da70f71d554aa1817) Fix GHSA-q3c8-9r63-7m6r: stop Apache request after include bailout

上流の修正との違い：

- **8.1**：上流のコミットがそのまま当たります。
- **8.0**：削除するブロックのコメントの綴りが上流と違う（`Therefor` / `Therefore`）ため、衝突を解消しただけです。コードの違いはありません。
- **7.4**：上記に加えて、`php_functions.c` の include の前後が上流と違う点を解消しています。
  また PHP 7.4 では `bool` 型が定義されていないので、`php_apache.h` に `#include <stdbool.h>` を追加しています。
- **5.6**：API の違いが大きく、パッチは当たらないため、7.4 向けの移植を元に手で書き直しました。主な違いは次のとおりです。
  - `TSRMLS_CC` / `TSRMLS_DC` などの引数（スレッドセーフ版の PHP 5 で必要）に合わせています。
  - include の実行中に bailout したかどうかの判定は、上流では `EG(vm_stack_top)` を比べています。
    PHP 5.6 にはこれがないので、呼び出しフレームを積む `EG(argument_stack)` とその `top` を比べています。
    この比較に使う値は、include の実行中（親のリクエストが動いている間）にだけ読みます。リクエストの外では `EG(argument_stack)` は解放済みか未初期化だからです。
  - include したスクリプトが例外などで終わり、呼び出し元が処理を続ける場合、上流は `EG(current_execute_data)` だけを元に戻します。
    PHP 5.6 は bailout で `EG(active_op_array)`、`EG(return_value_ptr_ptr)`、`EG(opline_ptr)`、`EG(in_execution)` も変わったままになるので、これらも元に戻しています。
    戻さないと、`virtual()` を呼んだ関数の戻り値が失われてワーカーが異常終了します（パッチなしの 5.6 でも起きる問題です）。
  - `ZEND_TLS` がないので、スレッドセーフ版では `static __thread`（Windows では `static __declspec(thread)`）、それ以外では `static` で定義しています。
  - 7.4 と同じく、`#include <stdbool.h>` を追加しています。

## ビルド

必要なもの：git、C コンパイラ、make、autoconf、bison、re2c、Apache の開発用パッケージ（`apxs`）。

```bash
# Debian / Ubuntu
sudo apt-get install -y git build-essential autoconf bison re2c pkg-config libxml2-dev libsqlite3-dev apache2-dev

# RHEL 系
sudo dnf install -y git gcc make autoconf bison re2c pkgconf libxml2-devel sqlite-devel httpd-devel
```

ビルドスクリプトは、php-src を取得してパッチを当て、`buildconf` → `configure` → `make` を実行します。

```bash
git clone https://github.com/nori-kamiya/php-legacy-apache2handler-backports.git
cd php-legacy-apache2handler-backports

# 最小構成（Apache モジュールの動作確認用）
scripts/build.sh 7.4

# 本番と同じ拡張を入れる場合は、今使っている configure オプションを後ろに並べる
# （php -i | grep "Configure Command" で確認できる）
scripts/build.sh 7.4 --with-mysqli --with-pdo-mysql --enable-mbstring --with-openssl
```

`--with-apxs2` はスクリプトが付けるので、オプションに含めなくて構いません。
ビルドが終わると `work/php-src-<version>/libs/` にモジュールができます（5.6 は `libphp5.so`、7.4 は `libphp7.so`、8.x は `libphp.so`）。

手作業で行う場合の手順は次のとおりです。

```bash
git clone --depth 1 --branch PHP-7.4-CVE-2026-109618-109619 https://github.com/php/php-src.git
cd php-src
git apply /path/to/patches/php-7.4-apache2handler-GHSA-6mvj-q3c8-backport.patch
./buildconf --force
./configure --with-apxs2=/usr/bin/apxs <今使っているオプション>
make -j"$(nproc)"
```

## インストール

既存のモジュールを差し替えて Apache を再起動します。差し替える前に、元のモジュールをバックアップしてください。

```bash
# 例：Debian / Ubuntu の PHP 7.4
sudo cp /usr/lib/apache2/modules/libphp7.4.so /usr/lib/apache2/modules/libphp7.4.so.orig
sudo cp work/php-src-7.4/libs/libphp7.so /usr/lib/apache2/modules/libphp7.4.so
sudo apachectl configtest && sudo systemctl restart apache2
```

ディストリビューションのパッケージに含まれていた拡張（`.so`）は、同じバージョンの ABI であれば
そのまま読み込めることが多いですが、保証はありません。同じソースからまとめてビルドし直すほうが確実です。

## テスト

PHP 8.2.37 で追加された上流の Apache 実機テスト（`sapi/apache2handler/tests`）を、ビルドしたモジュールに対して実行できます。
テストは一時的な Apache をローカルのポートで起動します。**root 以外のユーザーで**実行してください。

```bash
# 必要なもの：Apache の httpd（apache2 / httpd）と、run-tests.php を動かす PHP 8.x の CLI
scripts/test.sh 7.4 work/php-src-7.4/libs/libphp7.so
scripts/test.sh 5.6 work/php-src-5.6/libs/libphp5.so
```

上流のテスト20本に加えて、このリポジトリの [`tests/`](tests/) にあるテストも一緒に実行します。

- `virtual-exception-state.phpt`：`virtual()` で include したスクリプトが例外で終わったあとも、呼び出し元の関数が値を返し、相対パスの include が動くことを確認します。

use-after-free などのメモリエラーは、テストが成功していても見逃していることがあります。
AddressSanitizer を有効にしてビルドすると、そうしたエラーもテストの失敗として検出できます（テスト用です。本番では使わないでください）。

```bash
ASAN=1 WORKDIR=work-asan scripts/build.sh 7.4
scripts/test.sh 7.4 work-asan/php-src-7.4/libs/libphp7.so   # ASan の実行時ライブラリは自動で読み込む
```

### 検証結果

Ubuntu 24.04、Apache 2.4.58（prefork）、gcc 13.3 で確認しました。
「本家テスト」は PHP 8.2.37 の `sapi/apache2handler/tests` の20本、「追加テスト」はこのリポジトリの `tests/` の1本です。
ASan は AddressSanitizer を有効にしたビルド（`USE_ZEND_ALLOC=0`）での結果です。

| | パッチなし | パッチあり | パッチあり（ASan） | パッチなし（ASan） |
|---|---|---|---|---|
| 8.1 | 本家 11 / 20 成功 | 本家 20 / 20、追加 1 / 1 成功 | 21 / 21 成功、メモリエラーなし | — |
| 8.0 | 本家 11 / 20 成功 | 本家 20 / 20、追加 1 / 1 成功 | 21 / 21 成功、メモリエラーなし | — |
| 7.4 | 本家 10 / 20 成功 | 本家 18 / 20、追加 1 / 1 成功 | 失敗は同じ2本、メモリエラーなし | use-after-free を3本で検出 |
| 5.6 | 本家 8 / 20 成功 | 本家 17 / 20、追加 1 / 1 成功 | 失敗は同じ3本、メモリエラーなし | use-after-free を3本で検出、追加テストも失敗 |

- パッチなしでは、どのバージョンでも今回の脆弱性の再現テスト（`ghsa-6mvj-*`、`virtual-fatal-*`、`include-ssi-*`）が失敗し、パッチを当てるとすべて成功します。
- パッチを当てても残る失敗は、どれもパッチなしでも失敗するか、意図した挙動の変化です（「既知の問題」を参照）。
- パッチは、作成に関わっていない別のレビュアー（AI）が本家の修正と1行ずつ突き合わせて確認しています。
  8.1・8.0・7.4 は本家と同じ変更（綴りや PHP 7 との違いの吸収を除く）で、5.6 で指摘された不具合（3件）は直し、追加テストと ASan で確認しました。
- 5.6 のスレッドセーフ版（`--enable-maintainer-zts`）は、パッチを当てた Apache ハンドラーのファイルがエラーも警告もなくコンパイルできることまでを確認しました。
  モジュール全体のビルドは、PHP 5.6 の Zend パーサーが新しい bison（3.8）に対応していないため、パッチとは関係なく失敗します。スレッドセーフ版での動作は未検証です。

`scripts/test.sh` は、5.6 でもテストが動くように、`virtual-fatal-error.phpt` が配信するスクリプトの
PHP 7 の `??` 演算子を `isset()` に書き換えてから実行します。

## 既知の問題

### 7.4 / 5.6：`virtual()` 先での `exit()` で、呼び出し元も止まる

7.4 と 5.6 では `virtual.phpt` が失敗します。7.4 はパッチなしでは成功するので、**パッチによる挙動の変化**です。
5.6 はパッチなしでもこのテストが失敗し、ワーカーが異常終了していました。パッチを当てると、異常終了せずに呼び出し元が止まるようになります。

- `virtual()` や SSI で include したスクリプトが `exit()` すると、7.4 では呼び出し元のスクリプトの処理も止まります。
- 原因：PHP 8 の `exit()` は例外として通常どおりスタックを戻りますが、PHP 7.4 と 5.6 の `exit()` は致命的エラーと同じ bailout で処理を抜けます。
  上流の修正は「include の実行中に bailout したら、そのリクエストを続けない」ので、7.4 と 5.6 では `exit()` もこれに当たります。
- 7.4 と 5.6 の `exit()` は、致命的エラーと同じく VM スタックを戻さずに抜けます。修正前に呼び出し元が処理を続けていたのは、
  GHSA-q3c8 と同じ壊れた状態のまま続けていたということで、`exit()` も同じ脆弱性の経路です。
- `exit()`、クライアントの切断、致命的エラーは、Apache ハンドラーからは同じ bailout にしか見えず、区別する確実な方法がありません。
  区別できたとしても、スタックが戻っていない状態で処理を続ければ脆弱性が残ります。修正前の動作に戻すには、
  PHP 8.0 の「`exit()` でもスタックを戻す」仕組みをエンジンごと移植する必要があり、このリポジトリでは扱いません。
- 影響があるのは、PHP から PHP を include した場合だけです。HTML などの SSI ページから PHP を include した場合は、
  その PHP が通常のリクエストとして動くので変わりません。
- `virtual()` 先で `exit()` しているアプリでは出力が変わるので、事前に確認してください。

### 7.4 / 5.6：`virtual-client-disconnect.phpt` の失敗

パッチの有無にかかわらず失敗します（パッチによる劣化ではありません）。
7.4 で確認したところ、`ignore_user_abort` を有効にしたうえでクライアントが切断したとき、`virtual()` 先のスクリプトは実行されますが、
呼び出し元はそのあとの処理（テストでは結果ファイルの書き込み）まで進みません。パッチなしの 7.4 でも同じ結果です。

### 5.6：`fatal-error.phpt` の失敗

パッチの有無にかかわらず失敗します。テストが PHP 7 以降の形式のエラーメッセージ（`Uncaught Exception: test`）を期待しているためで、
PHP 5 は同じエラーを `Uncaught exception 'Exception' with message 'test'` と記録します。

### 全バージョン：include 中のメモリ上限超過で、リクエストが止まる

`virtual()` や SSI で include したスクリプトがメモリ上限（`memory_limit`）を超えると、呼び出し元の処理も止まります。
PHP 8.2.37 には、メモリ上限の超過を後回しにして処理を戻す仕組みがあり、呼び出し元が処理を続けます。この仕組みは 8.1 以前にはないため、
バックポートでは「include の実行中に bailout した」扱いになります。安全側の動作です。

## このパッチでは直らないもの

今回のリリースで修正された15件のうち、このリポジトリが扱うのは Apache モジュールの2件だけです。
ほかの修正（mysqlnd の gb18030 によるエスケープの回避 CVE-2026-151070 など）は含みません。
一覧は [PHP 8 ChangeLog](https://www.php.net/ChangeLog-8.php) と [php-src のセキュリティアドバイザリ](https://github.com/php/php-src/security/advisories) を参照してください。

## 当面の対策（パッチを当てられない場合）

- PHP で処理する ErrorDocument をやめる：`ErrorDocument 400 default`、`ErrorDocument 500 default`（GHSA-6mvj で実証された経路）
- `virtual()` と SSI で PHP を include しない（GHSA-q3c8）
- PHP-FPM に切り替える

## ライセンス

パッチは php-src のコードから派生しているので、[The PHP License, version 3.01](LICENSE-PHP) に従います。
スクリプトとドキュメントも同じライセンスで提供します。
