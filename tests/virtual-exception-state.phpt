--TEST--
Apache: the including script keeps working after an uncaught exception in a virtual() include
--DESCRIPTION--
Extra test for the backports (not part of php-src). An uncaught exception in
the included script ends that script, and the including script continues.
After that, a function that called virtual() must still return its value,
and relative includes must still resolve from the script's directory.
The served scripts use PHP 5.6 compatible syntax.
--SKIPIF--
<?php include "skipif.inc"; ?>
--FILE--
<?php

require_once "tester.inc";

$cfg = <<<EOT
php_admin_flag display_errors Off
php_admin_value include_path "/nonexistent"
EOT;

$code = [
    'index.php' => <<<'EOT'
    <?php
    function f($page) {
        virtual('/' . $page . '.php');
        return 1;
    }
    echo "before\n";
    $x = f(isset($_GET['include']) ? $_GET['include'] : 'throws');
    var_dump($x);
    include 'lib.php';
    echo "after\n";
    EOT,
    'throws.php' => <<<'EOT'
    <?php
    echo "throws\n";
    throw new Exception('test');
    EOT,
    'success.php' => <<<'EOT'
    <?php
    echo "success\n";
    EOT,
    'lib.php' => <<<'EOT'
    <?php
    echo "lib\n";
    EOT,
];

$tester = new Apache2Handler\Tester($cfg, $code);
$tester->start();
$tester->expectLogStartNotices();
$tester->request('include=success')->expectBody(['before', 'success', 'int(1)', 'lib', 'after']);
$tester->request()->expectBody(['before', 'throws', 'int(1)', 'lib', 'after']);
$tester->request()->expectBody(['before', 'throws', 'int(1)', 'lib', 'after']);
$tester->terminate();
$tester->expectLogTerminatingNotices();
$tester->close();

?>
Done
--EXPECT--
Done
--CLEAN--
<?php
require_once "tester.inc";
Apache2Handler\Tester::clean();
?>
