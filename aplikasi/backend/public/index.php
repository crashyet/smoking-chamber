<?php
declare(strict_types=1);

/**
 * SmokeMon REST API (PHP + MySQL).
 *
 * Jalankan: php -S 0.0.0.0:8080 -t backend/public backend/public/index.php
 *
 * Endpoint (semua JSON, waktu dalam ISO-8601 UTC):
 *   GET   /health
 *   GET   /units/{unit}/bootstrap            pengaturan + status kontrol terakhir
 *   PUT   /units/{unit}/settings             simpan pengaturan
 *   PUT   /units/{unit}/control              simpan status kontrol terakhir
 *   POST  /units/{unit}/telemetry            {samples: [...]}
 *   GET   /units/{unit}/telemetry?range=15m|1h|6h|24h
 *   POST  /units/{unit}/logs                 {entries: [...]}
 *   GET   /units/{unit}/logs?limit=50
 *   POST  /units/{unit}/alarms               buat alarm baru
 *   PATCH /units/{unit}/alarms/{id}          {action: mute|unmute|stop|resolve}
 *   GET   /units/{unit}/alarms?limit=20
 */

header('Content-Type: application/json; charset=utf-8');
header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Methods: GET, POST, PUT, PATCH, OPTIONS');
header('Access-Control-Allow-Headers: Content-Type');

if ($_SERVER['REQUEST_METHOD'] === 'OPTIONS') {
    http_response_code(204);
    exit;
}

final class HttpError extends Exception
{
    public function __construct(public readonly int $status, string $message)
    {
        parent::__construct($message);
    }
}

function respond(mixed $data, int $status = 200): never
{
    http_response_code($status);
    echo json_encode($data, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
    exit;
}

function db(): PDO
{
    static $pdo = null;
    if ($pdo) {
        return $pdo;
    }
    $file = __DIR__ . '/../config.local.php';
    $cfg = is_file($file) ? require $file : [];
    $env = fn(string $k, mixed $d) => getenv($k) !== false ? getenv($k) : ($cfg[strtolower($k)] ?? $d);
    $dsn = sprintf(
        'mysql:host=%s;port=%d;dbname=%s;charset=utf8mb4',
        $env('DB_HOST', '127.0.0.1'),
        (int) $env('DB_PORT', 3306),
        $env('DB_NAME', 'smokemon'),
    );
    $pdo = new PDO($dsn, $env('DB_USER', 'smokemon'), $env('DB_PASS', ''), [
        PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
        PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
        PDO::ATTR_EMULATE_PREPARES => false,
    ]);
    $pdo->exec("SET time_zone = '+00:00'");
    return $pdo;
}

function body(): array
{
    $raw = file_get_contents('php://input') ?: '';
    if ($raw === '') {
        return [];
    }
    $data = json_decode($raw, true);
    if (!is_array($data)) {
        throw new HttpError(400, 'Body harus JSON object');
    }
    return $data;
}

function int_in(array $src, string $key, int $min, int $max): int
{
    if (!isset($src[$key]) || !is_numeric($src[$key])) {
        throw new HttpError(422, "Field '$key' wajib berupa angka");
    }
    $v = (int) $src[$key];
    if ($v < $min || $v > $max) {
        throw new HttpError(422, "Field '$key' harus $min..$max");
    }
    return $v;
}

function num_in(array $src, string $key, float $min, float $max): float
{
    if (!isset($src[$key]) || !is_numeric($src[$key])) {
        throw new HttpError(422, "Field '$key' wajib berupa angka");
    }
    $v = (float) $src[$key];
    if ($v < $min || $v > $max) {
        throw new HttpError(422, "Field '$key' harus $min..$max");
    }
    return $v;
}

function bool_in(array $src, string $key): int
{
    if (!array_key_exists($key, $src) || !is_bool($src[$key])) {
        throw new HttpError(422, "Field '$key' wajib boolean");
    }
    return $src[$key] ? 1 : 0;
}

function str_in(array $src, string $key, int $maxLen): string
{
    $v = $src[$key] ?? null;
    if (!is_string($v) || trim($v) === '') {
        throw new HttpError(422, "Field '$key' wajib diisi");
    }
    return mb_substr(trim($v), 0, $maxLen);
}

/** Waktu klien (ISO-8601) -> DATETIME UTC; jika kosong/aneh pakai waktu server. */
function utc_time(mixed $iso): string
{
    if (is_string($iso) && $iso !== '') {
        try {
            $dt = new DateTimeImmutable($iso);
            $now = new DateTimeImmutable('now');
            // Tolak waktu yang terlalu jauh di masa depan (jam HP salah).
            if ($dt <= $now->modify('+5 minutes')) {
                return $dt->setTimezone(new DateTimeZone('UTC'))->format('Y-m-d H:i:s.v');
            }
        } catch (Exception) {
        }
    }
    return (new DateTimeImmutable('now', new DateTimeZone('UTC')))->format('Y-m-d H:i:s.v');
}

function iso(?string $dbTime): ?string
{
    if ($dbTime === null) {
        return null;
    }
    return (new DateTimeImmutable($dbTime, new DateTimeZone('UTC')))->format('Y-m-d\TH:i:s.v\Z');
}

function require_unit(string $unit): void
{
    $st = db()->prepare('SELECT 1 FROM units WHERE id = ?');
    $st->execute([$unit]);
    if (!$st->fetchColumn()) {
        throw new HttpError(404, "Unit '$unit' tidak ditemukan");
    }
}

function settings_row(string $unit): array
{
    $st = db()->prepare('SELECT * FROM settings WHERE unit_id = ?');
    $st->execute([$unit]);
    $r = $st->fetch() ?: [];
    return [
        'max_temp' => (int) ($r['max_temp'] ?? 240),
        'max_rpm' => (int) ($r['max_rpm'] ?? 2200),
        'auto_cutoff' => (bool) ($r['auto_cutoff'] ?? 1),
        'alarm_sound' => (bool) ($r['alarm_sound'] ?? 1),
        'soft_start' => (bool) ($r['soft_start'] ?? 1),
        'rpm_step' => (int) ($r['rpm_step'] ?? 50),
        'updated_at' => iso($r['updated_at'] ?? null),
    ];
}

function control_row(string $unit): array
{
    $st = db()->prepare('SELECT * FROM control_state WHERE unit_id = ?');
    $st->execute([$unit]);
    $r = $st->fetch() ?: [];
    return [
        'master_on' => (bool) ($r['master_on'] ?? 0),
        'heater_on' => (bool) ($r['heater_on'] ?? 1),
        'motor_on' => (bool) ($r['motor_on'] ?? 1),
        'temp_target' => (int) ($r['temp_target'] ?? 185),
        'rpm_target' => (int) ($r['rpm_target'] ?? 1450),
        'updated_at' => iso($r['updated_at'] ?? null),
    ];
}

function alarm_out(array $r): array
{
    return [
        'id' => (int) $r['id'],
        'triggered_at' => iso($r['triggered_at']),
        'type' => $r['alarm_type'],
        'temp_actual' => (float) $r['temp_actual'],
        'max_temp' => (int) $r['max_temp'],
        'rpm_actual' => (int) $r['rpm_actual'],
        'sensor' => $r['sensor'],
        'auto_cutoff' => (bool) $r['auto_cutoff'],
        'muted_at' => iso($r['muted_at']),
        'stopped_at' => iso($r['stopped_at']),
        'resolved_at' => iso($r['resolved_at']),
    ];
}

const RANGES = ['15m' => 900, '1h' => 3600, '6h' => 21600, '24h' => 86400];

// ---------------------------------------------------------------- routing

$method = $_SERVER['REQUEST_METHOD'];
$path = rtrim(parse_url($_SERVER['REQUEST_URI'], PHP_URL_PATH) ?: '/', '/') ?: '/';

try {
    if ($method === 'GET' && $path === '/health') {
        db()->query('SELECT 1');
        respond(['ok' => true, 'time' => iso(gmdate('Y-m-d H:i:s'))]);
    }

    if (!preg_match('#^/units/([A-Za-z0-9-]{1,16})(/.*)?$#', $path, $m)) {
        throw new HttpError(404, 'Endpoint tidak ditemukan');
    }
    $unit = $m[1];
    $sub = $m[2] ?? '';
    require_unit($unit);
    $pdo = db();

    // ---- bootstrap
    if ($method === 'GET' && $sub === '/bootstrap') {
        respond(['unit' => $unit, 'settings' => settings_row($unit), 'control' => control_row($unit)]);
    }

    // ---- settings
    if ($method === 'PUT' && $sub === '/settings') {
        $b = body();
        $step = int_in($b, 'rpm_step', 1, 1000);
        if (!in_array($step, [25, 50, 100], true)) {
            throw new HttpError(422, "Field 'rpm_step' harus 25, 50, atau 100");
        }
        $pdo->prepare(
            'INSERT INTO settings (unit_id, max_temp, max_rpm, auto_cutoff, alarm_sound, soft_start, rpm_step)
             VALUES (?, ?, ?, ?, ?, ?, ?)
             ON DUPLICATE KEY UPDATE max_temp = VALUES(max_temp), max_rpm = VALUES(max_rpm),
               auto_cutoff = VALUES(auto_cutoff), alarm_sound = VALUES(alarm_sound),
               soft_start = VALUES(soft_start), rpm_step = VALUES(rpm_step),
               updated_at = CURRENT_TIMESTAMP(3)'
        )->execute([
            $unit,
            int_in($b, 'max_temp', 100, 250),
            int_in($b, 'max_rpm', 600, 2400),
            bool_in($b, 'auto_cutoff'),
            bool_in($b, 'alarm_sound'),
            bool_in($b, 'soft_start'),
            $step,
        ]);
        respond(settings_row($unit));
    }

    // ---- control state
    if ($method === 'PUT' && $sub === '/control') {
        $b = body();
        $pdo->prepare(
            'INSERT INTO control_state (unit_id, master_on, heater_on, motor_on, temp_target, rpm_target)
             VALUES (?, ?, ?, ?, ?, ?)
             ON DUPLICATE KEY UPDATE master_on = VALUES(master_on), heater_on = VALUES(heater_on),
               motor_on = VALUES(motor_on), temp_target = VALUES(temp_target),
               rpm_target = VALUES(rpm_target), updated_at = CURRENT_TIMESTAMP(3)'
        )->execute([
            $unit,
            bool_in($b, 'master_on'),
            bool_in($b, 'heater_on'),
            bool_in($b, 'motor_on'),
            int_in($b, 'temp_target', 20, 250),
            int_in($b, 'rpm_target', 0, 2400),
        ]);
        respond(control_row($unit));
    }

    // ---- telemetry
    if ($method === 'POST' && $sub === '/telemetry') {
        $samples = body()['samples'] ?? null;
        if (!is_array($samples) || count($samples) > 2000) {
            throw new HttpError(422, "Field 'samples' wajib array (maks 2000)");
        }
        $st = $pdo->prepare(
            'INSERT INTO telemetry (unit_id, recorded_at, temp_actual, temp_target, rpm_actual, rpm_target,
               master_on, heater_on, motor_on, watts) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)'
        );
        $pdo->beginTransaction();
        foreach ($samples as $s) {
            if (!is_array($s)) {
                throw new HttpError(422, 'Setiap sample harus object');
            }
            $st->execute([
                $unit,
                utc_time($s['recorded_at'] ?? null),
                round(num_in($s, 'temp_actual', -40, 400), 1),
                int_in($s, 'temp_target', 0, 400),
                int_in($s, 'rpm_actual', 0, 5000),
                int_in($s, 'rpm_target', 0, 5000),
                bool_in($s, 'master_on'),
                bool_in($s, 'heater_on'),
                bool_in($s, 'motor_on'),
                int_in($s, 'watts', 0, 10000),
            ]);
        }
        $pdo->commit();
        respond(['inserted' => count($samples)], 201);
    }

    if ($method === 'GET' && $sub === '/telemetry') {
        $range = $_GET['range'] ?? '15m';
        if (!isset(RANGES[$range])) {
            throw new HttpError(422, 'range harus salah satu: ' . implode(', ', array_keys(RANGES)));
        }
        $secs = RANGES[$range];
        $bucket = max(5, intdiv($secs, 60)); // maks ~60 titik grafik
        $from = gmdate('Y-m-d H:i:s', time() - $secs);

        $st = $pdo->prepare(
            'SELECT AVG(temp_actual) avg_temp, MAX(temp_actual) peak_temp, AVG(rpm_actual) avg_rpm,
                    COUNT(*) n
             FROM telemetry WHERE unit_id = ? AND recorded_at >= ? AND master_on = 1'
        );
        $st->execute([$unit, $from]);
        $sum = $st->fetch();

        $st = $pdo->prepare(
            'SELECT FLOOR(UNIX_TIMESTAMP(recorded_at) / ?) * ? AS t,
                    AVG(temp_actual) temp, AVG(rpm_actual) rpm
             FROM telemetry WHERE unit_id = ? AND recorded_at >= ?
             GROUP BY t ORDER BY t'
        );
        $st->execute([$bucket, $bucket, $unit, $from]);
        $points = array_map(fn($r) => [
            't' => gmdate('Y-m-d\TH:i:s\Z', (int) $r['t']),
            'temp' => round((float) $r['temp'], 1),
            'rpm' => (int) round((float) $r['rpm']),
        ], $st->fetchAll());

        // Durasi sesi: sejak daya utama terakhir kali dinyalakan.
        $st = $pdo->prepare('SELECT master_on, recorded_at FROM telemetry WHERE unit_id = ?
                             ORDER BY recorded_at DESC LIMIT 1');
        $st->execute([$unit]);
        $last = $st->fetch();
        $duration = 0;
        if ($last && (int) $last['master_on'] === 1) {
            $st = $pdo->prepare(
                'SELECT MIN(recorded_at) FROM telemetry WHERE unit_id = ? AND master_on = 1 AND recorded_at >
                   COALESCE((SELECT MAX(recorded_at) FROM telemetry WHERE unit_id = ? AND master_on = 0),
                            \'1970-01-01\')'
            );
            $st->execute([$unit, $unit]);
            $start = $st->fetchColumn();
            if ($start) {
                $duration = max(0, (int) round(
                    (new DateTimeImmutable($last['recorded_at'], new DateTimeZone('UTC')))->format('U.v')
                    - (new DateTimeImmutable($start, new DateTimeZone('UTC')))->format('U.v')
                ));
            }
        }

        respond([
            'range' => $range,
            'from' => iso($from),
            'to' => iso(gmdate('Y-m-d H:i:s')),
            'summary' => [
                'avg_temp' => $sum['n'] ? round((float) $sum['avg_temp'], 1) : null,
                'peak_temp' => $sum['n'] ? round((float) $sum['peak_temp'], 1) : null,
                'avg_rpm' => $sum['n'] ? (int) round((float) $sum['avg_rpm']) : null,
                'samples' => (int) $sum['n'],
                'session_seconds' => $duration,
            ],
            'points' => $points,
        ]);
    }

    // ---- activity log
    if ($method === 'POST' && $sub === '/logs') {
        $entries = body()['entries'] ?? null;
        if (!is_array($entries) || count($entries) > 500) {
            throw new HttpError(422, "Field 'entries' wajib array (maks 500)");
        }
        $st = $pdo->prepare('INSERT INTO activity_log (unit_id, created_at, category, message, source)
                             VALUES (?, ?, ?, ?, ?)');
        $pdo->beginTransaction();
        foreach ($entries as $e) {
            if (!is_array($e)) {
                throw new HttpError(422, 'Setiap entry harus object');
            }
            $cat = $e['category'] ?? '';
            if (!in_array($cat, ['control', 'setting', 'alarm', 'system'], true)) {
                throw new HttpError(422, "category tidak valid: $cat");
            }
            $st->execute([$unit, utc_time($e['created_at'] ?? null), $cat,
                str_in($e, 'message', 255), str_in($e, 'source', 64)]);
        }
        $pdo->commit();
        respond(['inserted' => count($entries)], 201);
    }

    if ($method === 'GET' && $sub === '/logs') {
        $limit = max(1, min(200, (int) ($_GET['limit'] ?? 50)));
        $st = $pdo->prepare("SELECT id, created_at, category, message, source FROM activity_log
                             WHERE unit_id = ? ORDER BY created_at DESC, id DESC LIMIT $limit");
        $st->execute([$unit]);
        respond(array_map(fn($r) => [
            'id' => (int) $r['id'],
            'created_at' => iso($r['created_at']),
            'category' => $r['category'],
            'message' => $r['message'],
            'source' => $r['source'],
        ], $st->fetchAll()));
    }

    // ---- alarms
    if ($method === 'POST' && $sub === '/alarms') {
        $b = body();
        $pdo->prepare(
            'INSERT INTO alarms (unit_id, triggered_at, alarm_type, temp_actual, max_temp, rpm_actual, sensor, auto_cutoff)
             VALUES (?, ?, ?, ?, ?, ?, ?, ?)'
        )->execute([
            $unit,
            utc_time($b['triggered_at'] ?? null),
            'overheat',
            round(num_in($b, 'temp_actual', -40, 400), 1),
            int_in($b, 'max_temp', 0, 400),
            int_in($b, 'rpm_actual', 0, 5000),
            str_in($b, 'sensor', 64),
            bool_in($b, 'auto_cutoff'),
        ]);
        $st = $pdo->prepare('SELECT * FROM alarms WHERE id = ?');
        $st->execute([(int) $pdo->lastInsertId()]);
        respond(alarm_out($st->fetch()), 201);
    }

    if ($method === 'PATCH' && preg_match('#^/alarms/(\d+)$#', $sub, $am)) {
        $col = match (body()['action'] ?? '') {
            'mute' => 'muted_at = UTC_TIMESTAMP(3)',
            'unmute' => 'muted_at = NULL',
            'stop' => 'stopped_at = COALESCE(stopped_at, UTC_TIMESTAMP(3))',
            'resolve' => 'resolved_at = COALESCE(resolved_at, UTC_TIMESTAMP(3))',
            default => throw new HttpError(422, 'action harus mute, unmute, stop, atau resolve'),
        };
        $st = $pdo->prepare("UPDATE alarms SET $col WHERE id = ? AND unit_id = ?");
        $st->execute([(int) $am[1], $unit]);
        $st = $pdo->prepare('SELECT * FROM alarms WHERE id = ? AND unit_id = ?');
        $st->execute([(int) $am[1], $unit]);
        $row = $st->fetch();
        if (!$row) {
            throw new HttpError(404, 'Alarm tidak ditemukan');
        }
        respond(alarm_out($row));
    }

    if ($method === 'GET' && $sub === '/alarms') {
        $limit = max(1, min(200, (int) ($_GET['limit'] ?? 20)));
        $st = $pdo->prepare("SELECT * FROM alarms WHERE unit_id = ? ORDER BY triggered_at DESC LIMIT $limit");
        $st->execute([$unit]);
        respond(array_map('alarm_out', $st->fetchAll()));
    }

    throw new HttpError(404, 'Endpoint tidak ditemukan');
} catch (HttpError $e) {
    if (isset($pdo) && $pdo->inTransaction()) {
        $pdo->rollBack();
    }
    respond(['error' => $e->getMessage()], $e->status);
} catch (Throwable $e) {
    if (isset($pdo) && $pdo->inTransaction()) {
        $pdo->rollBack();
    }
    error_log('[smokemon] ' . $e);
    respond(['error' => 'Kesalahan server'], 500);
}
