# php-legacy-apache2handler-backports

サポートが終了した PHP 8.1 / 8.0 / 7.4 の Apache モジュール（mod_php、apache2handler SAPI）に、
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

当てる元は、2026年10月に PHP セキュリティチームが PHP2Shell（CVE-2026-109618 / 109619）向けに公開した、
最小限のバックポートのブランチです。10月の修正を含まないソースに当てると、衝突したり動かなかったりする可能性があります。
ディストリビューションやベンダーが独自のパッチを当てたソースでも同様です。

PHP 5.6 は Apache ハンドラーの API が大きく違うため、このリポジトリでは扱っていません。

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
ビルドが終わると `work/php-src-<version>/libs/` にモジュールができます（7.4 は `libphp7.so`、8.x は `libphp.so`）。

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
```

### 検証結果

Ubuntu 24.04、Apache 2.4.58（prefork）、gcc 13.3 で確認しました。

| | パッチなし | パッチあり |
|---|---|---|
| 8.1 | — | 20 / 20 成功 |
| 8.0 | — | 20 / 20 成功 |
| 7.4 | 10 / 20 成功（GHSA の再現テストを含む10本が失敗） | 18 / 20 成功 |

パッチなしの 7.4 では、今回の脆弱性のテストが失敗し、パッチを当てると成功に変わることを確認しています。

## 既知の問題

### 7.4：`virtual()` 先での `exit()` で、呼び出し元も止まる

7.4 では `virtual.phpt` が失敗します。パッチなしでは成功するので、**パッチによる挙動の変化**です。

- `virtual()` や SSI で include したスクリプトが `exit()` すると、7.4 では呼び出し元のスクリプトの処理も止まります。
- 原因：PHP 8 の `exit()` は例外として通常どおりスタックを戻りますが、PHP 7.4 の `exit()` は致命的エラーと同じ bailout で処理を抜けます。
  上流の修正は「include の実行中に bailout したら、そのリクエストを続けない」ので、7.4 では `exit()` もこれに当たります。
- 7.4 の `exit()` は、致命的エラーと同じく VM スタックを戻さずに抜けるので、修正前の 7.4 では `exit()` も同じ壊れた状態を作る経路だった可能性があります。
  その意味ではこの変化は安全側ですが、`virtual()` 先で `exit()` しているアプリでは出力が変わります。

### 7.4：`virtual-client-disconnect.phpt` の失敗

パッチの有無にかかわらず失敗します（パッチによる劣化ではありません）。
`ignore_user_abort` を有効にしたうえでクライアントが切断したとき、7.4 では `virtual()` が実行されません。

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
