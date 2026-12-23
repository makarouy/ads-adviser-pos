<?php
/*
 * Ads Adviser POS: ទទួល Backup រាល់យប់ ហើយរក្សាទុកក្រៅ website (…/pos-backup)។
 * ហៅដោយ database តែប៉ុណ្ណោះ ជាមួយសំបុត្រប្រើម្តង។ គ្មានសំបុត្រត្រឹមត្រូវ គ្មានអ្វីកើតឡើងទេ។
 * File នេះមិនមានពាក្យសម្ងាត់ ឬ key សម្ងាត់ទេ។
 */
ini_set('display_errors', '0');
header('Content-Type: application/json');
header('Cache-Control: no-store');
const KEEP_DAYS = 14;    // Backup ចុងក្រោយ
const KEEP_MONTHS = 12;  // មួយក្នុងមួយខែ

function stop($code, $msg) { http_response_code($code); echo json_encode(['ok' => $code === 200, 'msg' => $msg]); exit; }

$in = $_SERVER['REQUEST_METHOD'] === 'POST' ? json_decode((string)file_get_contents('php://input', false, null, 0, 1000), true) : null;
$ticket = is_array($in) && isset($in['ticket']) && is_string($in['ticket']) ? $in['ticket'] : '';
if (!preg_match('/^[0-9a-f]{64}$/D', $ticket)) stop(404, 'not found');

$conf = (string)@file_get_contents(__DIR__ . '/config.js');
if (!preg_match('/SUPABASE_URL:\s*[\'"](https?:\/\/[^\'"]+)[\'"]/', $conf, $u) || !preg_match('/SUPABASE_KEY:\s*[\'"]([^\'"]+)[\'"]/', $conf, $k)) stop(500, 'config');
$api = rtrim($u[1], '/') . '/rest/v1/rpc/';
$key = $k[1];

function rpc($fn, $args) {
    global $api, $key;
    for ($try = 1; ; $try++) {
        $c = curl_init($api . $fn);
        curl_setopt_array($c, [CURLOPT_POST => true, CURLOPT_POSTFIELDS => json_encode($args), CURLOPT_RETURNTRANSFER => true, CURLOPT_CONNECTTIMEOUT => 10, CURLOPT_TIMEOUT => 40,
            CURLOPT_HTTPHEADER => ['Content-Type: application/json', 'apikey: ' . $key]]);
        $body = curl_exec($c);
        $code = curl_getinfo($c, CURLINFO_RESPONSE_CODE);
        curl_close($c);
        if ($body !== false && $code >= 200 && $code < 300) return $body === '' ? null : json_decode($body, false, 512, JSON_THROW_ON_ERROR);
        if ($try >= 3 || ($code >= 400 && $code < 500)) throw new Exception($fn . ' ' . $code);
        sleep(2);
    }
}

// ពិនិត្យសំបុត្រជាមុន មុននឹងប៉ះ disk
try { $plan = rpc('backup_part', ['p_ticket' => $ticket]); } catch (Throwable $e) { stop(404, 'not found'); }

ignore_user_abort(true);
@set_time_limit(540);
umask(0077);
$dir = dirname(__DIR__) . '/pos-backup';
$tmp = '';
$name = '';
$finished = false;

function finish($ok, $bytes, $rows, $err) {
    global $ticket, $name, $finished;
    $finished = true;
    rpc('backup_done', ['p_ticket' => $ticket, 'p_ok' => $ok, 'p_file' => $ok ? $name : '', 'p_bytes' => $bytes, 'p_rows' => $rows, 'p_err' => $err]);
}
register_shutdown_function(function () {
    global $finished, $tmp;
    if ($finished) return;
    if ($tmp !== '') @unlink($tmp);
    try { finish(false, 0, 0, 'Hosting ឈប់កណ្តាលទី'); } catch (Throwable $e) {}
});

/* លុបតែ file Backup ចាស់របស់ខ្លួន៖ ទុកចុងក្រោយ KEEP_DAYS និងដំបូងនៃខែនីមួយៗ KEEP_MONTHS */
function prune($dir) {
    $all = array_values(array_filter(scandir($dir) ?: [], function ($f) { return (bool)preg_match('/^ads-pos-\d{8}-\d{6}\.json\.gz$/D', $f); }));
    rsort($all);
    $keep = array_slice($all, 0, KEEP_DAYS);
    $months = [];
    foreach (array_reverse($all) as $f) { $m = substr($f, 8, 6); if (!isset($months[$m])) $months[$m] = $f; }
    krsort($months);
    $keep = array_merge($keep, array_slice(array_values($months), 0, KEEP_MONTHS));
    foreach (array_diff($all, $keep) as $f) @unlink($dir . '/' . $f);
}

try {
    if (!is_dir($dir) && !mkdir($dir, 0700)) throw new Exception('បង្កើត folder មិនបាន');
    if (!is_file($dir . '/.htaccess')) file_put_contents($dir . '/.htaccess', "Require all denied\n");
    $lock = fopen($dir . '/.lock', 'c');
    if (!$lock || !flock($lock, LOCK_EX | LOCK_NB)) throw new Exception('Backup មួយទៀតកំពុងរត់');

    $now = new DateTime('now', new DateTimeZone('Asia/Phnom_Penh'));
    $name = 'ads-pos-' . $now->format('Ymd-His') . '.json.gz';
    $tmp = $dir . '/' . $name . '.part';
    $gz = gzopen($tmp, 'wb6');
    if (!$gz) throw new Exception('សរសេរ file មិនបាន');
    $flags = JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES | JSON_PRESERVE_ZERO_FRACTION | JSON_THROW_ON_ERROR;
    $len = 0;
    $put = function ($s) use ($gz, &$len) { if (gzwrite($gz, $s) !== strlen($s)) throw new Exception('កន្លែងទុកពេញ'); $len += strlen($s); };
    $put('{"app":"Ads Adviser POS","auto":true,"at":' . json_encode($now->format('c')) . ',"seq":' . json_encode($plan->seq, $flags) . ',"tables":{');
    $total = 0;
    foreach ($plan->tables as $i => $t) {
        $put(($i ? ',' : '') . json_encode($t) . ':[');
        for ($from = 0; ; ) {
            $r = rpc('backup_part', ['p_ticket' => $ticket, 'p_table' => $t, 'p_from' => $from]);
            foreach ($r->rows as $j => $row) $put(($from + $j ? ',' : '') . "\n" . json_encode($row, $flags));
            $n = count($r->rows);
            $from += $n;
            if ($n < $r->size) break;
        }
        $total += $from;
        $put(']');
    }
    $put('},"rows":' . $total . '}');
    if (!gzclose($gz)) throw new Exception('កន្លែងទុកពេញ');

    // អានឡើងវិញទាំងមូល ដើម្បីប្រាកដថា file ល្អ
    $gz = gzopen($tmp, 'rb');
    $read = 0;
    $tail = '';
    while (!gzeof($gz)) { $s = gzread($gz, 65536); if ($s === false || $s === '') break; $read += strlen($s); $tail = substr($tail . $s, -40); }
    gzclose($gz);
    $end = '},"rows":' . $total . '}';
    if ($read !== $len || substr($tail, -strlen($end)) !== $end) throw new Exception('ពិនិត្យ file មិនត្រូវ');
    if (!rename($tmp, $dir . '/' . $name)) throw new Exception('សរសេរ file មិនបាន');
    $tmp = '';
    prune($dir);
    finish(true, filesize($dir . '/' . $name), $total, '');
    stop(200, 'saved');
} catch (Throwable $e) {
    if ($tmp !== '') @unlink($tmp);
    if (!$finished) try { finish(false, 0, 0, $e->getMessage()); } catch (Throwable $x) {}
    stop(500, 'failed');
}
