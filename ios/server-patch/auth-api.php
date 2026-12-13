<?php
/**
 * TakoLogs v30 — Auth API (SQLite backend)
 * Endpoints: signup, login, logout, verify-email, forgot-password,
 *            reset-password, session
 * Usage: auth-api.php?action=login  (POST JSON)
 */

require __DIR__ . '/db.php';
require __DIR__ . '/config.php';

header('Content-Type: application/json; charset=utf-8');
header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Methods: POST, GET, OPTIONS');
header('Access-Control-Allow-Headers: Content-Type, Authorization');
header('Access-Control-Max-Age: 86400');
if (($_SERVER['REQUEST_METHOD'] ?? '') === 'OPTIONS') {
  http_response_code(204);
  exit;
}

$action = (string)($_GET['action'] ?? '');
$data = tako_body();

// ---------- helpers ----------
function session_lifetime_min() { return 60 * 24 * 30; } // 30 days

function issue_session(PDO $db, string $userId): string
{
  $token = tako_token(32);
  $expires = date('Y-m-d H:i:s', time() + session_lifetime_min() * 60);
  $st = $db->prepare('INSERT INTO sessions (token, user_id, expires_at) VALUES (?, ?, ?)');
  $st->execute([$token, $userId, $expires]);
  return $token;
}

function find_user_by_email(PDO $db, string $email): ?array
{
  $st = $db->prepare('SELECT * FROM users WHERE email = ?');
  $st->execute([$email]);
  $u = $st->fetch();
  return $u ?: null;
}

function is_rate_limited(PDO $db, string $ip, string $email, int $windowSec = 900, int $max = 5): bool
{
  $since = time() - $windowSec;
  $db->prepare("DELETE FROM login_attempts WHERE attempt_at < ? AND email != '__signup_marker__'")->execute([$since]);
  $st = $db->prepare('SELECT COUNT(*) AS c FROM login_attempts WHERE email = ? AND attempt_at > ?');
  $st->execute([$email, $since]);
  $byEmail = (int)$st->fetchColumn();
  $st = $db->prepare('SELECT COUNT(*) AS c FROM login_attempts WHERE ip = ? AND attempt_at > ?');
  $st->execute([$ip, $since]);
  $byIp = (int)$st->fetchColumn();
  return $byEmail >= $max || $byIp >= $max * 4;
}

function record_attempt(PDO $db, string $ip, string $email): void
{
  $db->prepare('INSERT INTO login_attempts (ip, email, attempt_at) VALUES (?, ?, ?)')
    ->execute([$ip, $email, time()]);
}

function send_email(string $to, string $subject, string $html): array
{
  $key = tako_resend_key();
  if ($key === '') {
    return ['ok' => false, 'error' => 'missing_resend_key'];
  }
  $payload = json_encode([
    'from' => TAKO_MAIL_FROM,
    'to' => [$to],
    'subject' => $subject,
    'html' => $html,
  ]);
  if (!is_string($payload) || $payload === '') {
    return ['ok' => false, 'error' => 'json_encode_failed'];
  }
  $result = null;
  if (function_exists('curl_init')) {
    $ch = curl_init('https://api.resend.com/emails');
    @curl_setopt_array($ch, [
      CURLOPT_POST => true,
      CURLOPT_HTTPHEADER => [
        'Authorization: Bearer ' . $key,
        'Content-Type: application/json',
      ],
      CURLOPT_POSTFIELDS => $payload,
      CURLOPT_RETURNTRANSFER => true,
      CURLOPT_TIMEOUT => 12,
      CURLOPT_CONNECTTIMEOUT => 8,
      CURLOPT_USERAGENT => 'TakoLogs/30',
    ]);
    $curlBody = curl_exec($ch);
    $curlCode = (int)curl_getinfo($ch, CURLINFO_HTTP_CODE);
    $curlErr = curl_error($ch);
    $ok = $curlBody !== false && $curlCode >= 200 && $curlCode < 300;
    $json = $curlBody === false ? [] : json_decode((string)$curlBody, true);
    if (PHP_VERSION_ID < 80000) {
      curl_close($ch);
    }
    $result = [
      'ok' => $ok,
      'error' => !$ok ? (($json['message'] ?? '') ?: ($curlErr ?: 'resend_http_' . $curlCode)) : null,
      'code' => $curlCode,
    ];
  } else {
    $ctx = stream_context_create([
      'http' => [
        'method' => 'POST',
        'header' => "Authorization: Bearer $key\r\nContent-Type: application/json\r\n",
        'content' => $payload,
        'timeout' => 12,
        'ignore_errors' => true,
      ],
    ]);
    $body = @file_get_contents('https://api.resend.com/emails', false, $ctx);
    $code = 502;
    if ($body !== false) {
      $hdrs = function_exists('http_get_last_response_headers')
        ? http_get_last_response_headers()
        : (isset($GLOBALS['http_response_header']) ? $GLOBALS['http_response_header'] : []);
      if (isset($hdrs[0]) && preg_match('/\s(\d{3})\s/', $hdrs[0], $m)) {
        $code = (int)$m[1];
      }
    }
    $ok = $body !== false && $code >= 200 && $code < 300;
    $json = $body === false ? [] : json_decode((string)$body, true);
    $result = [
      'ok' => $ok,
      'error' => !$ok ? (($json['message'] ?? '') ?: ($body === false ? 'fopen_resend' : (string)$body)) : null,
      'code' => $code,
    ];
  }
  if (!$result['ok']) {
    @file_put_contents(
      __DIR__ . '/data/sendmail-errors.log',
      '[' . date('c') . '] to=' . $to . ' err=' . $result['error'] . "\n",
      FILE_APPEND
    );
  }
  return $result;
}

function verify_email_html(string $url): string
{
  $domain = parse_url($url, PHP_URL_HOST) ?: 'takologs';
  return '<div style="font-family:Arial,sans-serif;max-width:520px;margin:0 auto;padding:24px;color:#2b2520">'
    . '<h1 style="font-size:22px;margin:0 0 12px;color:#c9704f">TakoLogs</h1>'
    . '<p style="font-size:15px;line-height:1.6;color:#4a423a">Bonjour,<br>'
    . 'Confirme ton adresse email pour activer ton compte TakoLogs.</p>'
    . '<a href="' . htmlspecialchars($url, ENT_QUOTES, 'UTF-8') . '" style="display:inline-block;background:#c9704f;color:#fff;text-decoration:none;padding:12px 22px;border-radius:12px;font-weight:bold;font-size:15px">'
    . 'Vérifier mon adresse email</a>'
    . '<p style="margin-top:20px;font-size:13px;color:#8a7f74">Ce lien expire dans 24 heures. Si tu n\'es pas à l\'origine de cette inscription, ignore cet email.</p>'
    . '<p style="font-size:12px;color:#b0a79e">© ' . date('Y') . ' ' . htmlspecialchars($domain) . ' — réduction des risques</p>'
    . '</div>';
}

function reset_password_html(string $url): string
{
  return '<div style="font-family:Arial,sans-serif;max-width:520px;margin:0 auto;padding:24px;color:#2b2520">'
    . '<h1 style="font-size:22px;margin:0 0 12px;color:#c9704f">TakoLogs</h1>'
    . '<p style="font-size:15px;line-height:1.6;color:#4a423a">Bonjour,<br>'
    . 'Tu as demandé la réinitialisation de ton mot de passe TakoLogs.</p>'
    . '<a href="' . htmlspecialchars($url, ENT_QUOTES, 'UTF-8') . '" style="display:inline-block;background:#c9704f;color:#fff;text-decoration:none;padding:12px 22px;border-radius:12px;font-weight:bold;font-size:15px">'
    . 'Réinitialiser mon mot de passe</a>'
    . '<p style="margin-top:20px;font-size:13px;color:#8a7f74">Ce lien expire dans 1 heure. Si tu n\'es pas à l\'origine de cette demande, ignore cet email.</p>'
    . '<p style="font-size:12px;color:#b0a79e">© ' . date('Y') . ' — TakoLogs</p>'
    . '</div>';
}

function public_user(array $u): array
{
  return [
    'id' => $u['id'],
    'email' => $u['email'],
    'name' => $u['name'],
    'emailVerified' => (bool)(int)$u['email_verified'],
    'createdAt' => $u['created_at'],
    'lastLogin' => $u['last_login'],
  ];
}

switch ($action) {

 // ---------------- SIGNUP ----------------
 case 'signup':
   $email = trim(strtolower((string)($data['email'] ?? '')));
   $name = trim((string)($data['name'] ?? ''));
   $pass = (string)($data['password'] ?? '');
   if ($email === '' || !filter_var($email, FILTER_VALIDATE_EMAIL) || mb_strlen($email) > 254) {
     tako_fail('invalid_email', 400);
   }
   if (mb_strlen($name) < 1 || mb_strlen($name) > 80) {
     tako_fail('invalid_name', 400);
   }
   if (mb_strlen($pass) < 8 || mb_strlen($pass) > 128) {
     tako_fail('weak_password', 400);
   }
   $db = tako_db();
   if (find_user_by_email($db, $email)) {
     tako_fail('email_taken', 409);
   }
   $ip = tako_client_ip();
   // signup rate limit: 8 per 6 hours per IP (marker rows in login_attempts)
   $since = time() - 6 * 3600;
   $db->prepare("DELETE FROM login_attempts WHERE email = '__signup_marker__' AND attempt_at < ?")->execute([$since]);
   $st = $db->prepare("SELECT COUNT(*) AS c FROM login_attempts WHERE ip = ? AND email = '__signup_marker__' AND attempt_at > ?");
   $st->execute([$ip, $since]);
   $signups = (int)$st->fetchColumn();
   if ($signups >= 8) {
     tako_fail('too_many_signups', 429);
   }

   $userId = tako_uuid();
   $passHash = password_hash($pass, PASSWORD_DEFAULT, ['cost' => 12]);
   $verifyToken = tako_token(24);
   $verifyExpires = time() + 24 * 3600;
   $st = $db->prepare('INSERT INTO users (id, email, name, pass_hash, verify_token, verify_expires) VALUES (?, ?, ?, ?, ?, ?)');
   $st->execute([$userId, $email, $name, $passHash, $verifyToken, $verifyExpires]);

   // Track signup for rate limiting (marker email)
   $db->prepare('INSERT INTO login_attempts (ip, email, attempt_at) VALUES (?, ?, ?)')
     ->execute([$ip, '__signup_marker__', time()]);

   $base = tako_base_url();
   $dir = rtrim(str_replace('\\', '/', dirname($_SERVER['SCRIPT_NAME'] ?? '/')), '/');
   $verifyUrl = $base . $dir . '/#/verify?token=' . $verifyToken;
   $mailRes = send_email($email, 'Vérifie ton adresse email — TakoLogs', verify_email_html($verifyUrl));
   tako_ok(['userId' => $userId, 'emailSent' => $mailRes['ok'], 'mailError' => $mailRes['ok'] ? null : (string)$mailRes['error']]);

 // ---------------- LOGIN ----------------
 case 'login':
   $email = trim(strtolower((string)($data['email'] ?? '')));
   $pass = (string)($data['password'] ?? '');
   if ($email === '' || $pass === '') tako_fail('missing', 400);
   $db = tako_db();
   $ip = tako_client_ip();
   if (is_rate_limited($db, $ip, $email)) {
     tako_fail('too_many_attempts', 429);
   }
$u = find_user_by_email($db, $email);
    if (!$u || !password_verify($pass, $u['pass_hash'])) {
      record_attempt($db, $ip, $email);
      tako_fail('invalid_credentials', 401);
    }
    $db->prepare("UPDATE users SET last_login = datetime('now') WHERE id = ?")->execute([$u['id']]);
   // Rehash if needed (legacy/weak)
   if (password_needs_rehash($u['pass_hash'], PASSWORD_DEFAULT, ['cost' => 12])) {
     $db->prepare('UPDATE users SET pass_hash = ? WHERE id = ?')->execute([password_hash($pass, PASSWORD_DEFAULT, ['cost' => 12]), $u['id']]);
   }
   $token = issue_session($db, $u['id']);
   tako_ok(['token' => $token, 'user' => public_user($u)]);

 // ---------------- LOGOUT ----------------
 case 'logout':
   $token = (string)($data['token'] ?? '');
   if ($token !== '') {
     $db = tako_db();
     $db->prepare('DELETE FROM sessions WHERE token = ?')->execute([$token]);
   }
   tako_ok();

 // ---------------- VERIFY EMAIL ----------------
 case 'verify-email':
   $token = (string)($data['token'] ?? $_GET['token'] ?? '');
   if ($token === '') tako_fail('missing', 400);
   $db = tako_db();
   $st = $db->prepare('SELECT * FROM users WHERE verify_token = ?');
   $st->execute([$token]);
   $u = $st->fetch();
   if (!$u) tako_fail('invalid_token', 400);
   if ((int)$u['verify_expires'] < time()) {
     $db->prepare('DELETE FROM users WHERE id = ?')->execute([$u['id']]);
     tako_fail('token_expired', 400);
   }
   $db->prepare('UPDATE users SET email_verified = 1, verify_token = NULL, verify_expires = NULL WHERE id = ?')
     ->execute([$u['id']]);
   tako_ok();

 // ---------------- FORGOT PASSWORD ----------------
 case 'forgot-password':
   $email = trim(strtolower((string)($data['email'] ?? '')));
   if (!filter_var($email, FILTER_VALIDATE_EMAIL)) tako_fail('invalid_email', 400);
   $db = tako_db();
   $u = find_user_by_email($db, $email);
   // Always return ok regardless of existence to avoid email enumeration
   if (!$u) tako_ok(['emailSent' => true]);
   $resetToken = tako_token(24);
   $resetExpires = time() + 3600;
   $db->prepare('UPDATE users SET reset_token = ?, reset_expires = ? WHERE id = ?')
     ->execute([$resetToken, $resetExpires, $u['id']]);
   $base = tako_base_url();
   $dir = rtrim(str_replace('\\', '/', dirname($_SERVER['SCRIPT_NAME'] ?? '/')), '/');
   $resetUrl = $base . $dir . '/#/reset?token=' . $resetToken;
   $mailRes = send_email($email, 'Réinitialise ton mot de passe — TakoLogs', reset_password_html($resetUrl));
   tako_ok(['emailSent' => $mailRes['ok'], 'mailError' => $mailRes['ok'] ? null : (string)$mailRes['error']]);

 // ---------------- RESET PASSWORD ----------------
 case 'reset-password':
   $token = (string)($data['token'] ?? '');
   $pass = (string)($data['password'] ?? '');
   if ($token === '' || mb_strlen($pass) < 8 || mb_strlen($pass) > 128) {
     tako_fail('invalid_input', 400);
   }
   $db = tako_db();
   $st = $db->prepare('SELECT * FROM users WHERE reset_token = ?');
   $st->execute([$token]);
   $u = $st->fetch();
   if (!$u) tako_fail('invalid_token', 400);
   if ((int)$u['reset_expires'] < time()) tako_fail('token_expired', 400);
   $db->prepare('UPDATE users SET pass_hash = ?, reset_token = NULL, reset_expires = NULL WHERE id = ?')
     ->execute([password_hash($pass, PASSWORD_DEFAULT, ['cost' => 12]), $u['id']]);
   $db->prepare('DELETE FROM sessions WHERE user_id = ?')->execute([$u['id']]); // revoke all sessions
   tako_ok();

 // ---------------- SESSION (validate token) ----------------
 case 'session':
   $token = (string)($_GET['token'] ?? $data['token'] ?? '');
   $db = tako_db();
   $st = $db->prepare(
     "SELECT u.* FROM sessions s JOIN users u ON u.id = s.user_id WHERE s.token = ? AND s.expires_at > datetime('now')"
   );
   $st->execute([$token]);
   $u = $st->fetch();
   if (!$u) tako_fail('invalid_session', 401);
   tako_ok(['user' => public_user($u)]);

 // ---------------- DIAGNOSE (Resend health check, read-only) ----------------
 case 'diagnose':
   $db = tako_db();
   $ip = tako_client_ip();
   $db->prepare("DELETE FROM login_attempts WHERE email = '__diag_marker__' AND attempt_at < ?")->execute([time() - 900]);
   $st = $db->prepare("SELECT COUNT(*) AS c FROM login_attempts WHERE ip = ? AND email = '__diag_marker__' AND attempt_at > ?");
   $st->execute([$ip, time() - 900]);
   if ((int)$st->fetchColumn() >= 10) tako_fail('too_many_requests', 429);
   $db->prepare('INSERT INTO login_attempts (ip, email, attempt_at) VALUES (?, ?, ?)')
     ->execute([$ip, '__diag_marker__', time()]);

   $key = tako_resend_key();
   $fromAddr = '';
   if (preg_match('/<([^>]+)>/', TAKO_MAIL_FROM, $m)) $fromAddr = $m[1];
   elseif (filter_var(TAKO_MAIL_FROM, FILTER_VALIDATE_EMAIL)) $fromAddr = TAKO_MAIL_FROM;
   $fromDomain = '';
   $atPos = strpos($fromAddr, '@');
   if ($atPos !== false) $fromDomain = substr($fromAddr, $atPos + 1);
   $out = [
     'keySet' => $key !== '',
     'keyValid' => null,
     'resendDomains' => [],
     'fromDomain' => $fromDomain,
     'domainVerified' => null,
     'lastSendmailErrors' => [],
   ];
   if ($key === '') {
     $out['error'] = 'missing_resend_key';
     tako_ok($out);
   }
   if (function_exists('curl_init')) {
     $ch = curl_init('https://api.resend.com/domains');
     @curl_setopt_array($ch, [
       CURLOPT_HTTPHEADER => ['Authorization: Bearer ' . $key],
       CURLOPT_RETURNTRANSFER => true,
       CURLOPT_TIMEOUT => 12,
       CURLOPT_CONNECTTIMEOUT => 8,
       CURLOPT_USERAGENT => 'TakoLogs/30',
     ]);
     $dBody = curl_exec($ch);
     $dCode = (int)curl_getinfo($ch, CURLINFO_HTTP_CODE);
     $dErr = curl_error($ch);
     if (PHP_VERSION_ID < 80000) curl_close($ch);
   } else {
     $ctx = stream_context_create([
       'http' => [
         'method' => 'GET',
         'header' => "Authorization: Bearer $key\r\n",
         'timeout' => 12,
         'ignore_errors' => true,
       ],
     ]);
     $dBody = @file_get_contents('https://api.resend.com/domains', false, $ctx);
     $dCode = 502;
     if ($dBody !== false) {
       $hdrs = function_exists('http_get_last_response_headers')
         ? http_get_last_response_headers()
         : (isset($GLOBALS['http_response_header']) ? $GLOBALS['http_response_header'] : []);
       if (isset($hdrs[0]) && preg_match('/\s(\d{3})\s/', $hdrs[0], $m2)) $dCode = (int)$m2[1];
     }
     $dErr = $dBody === false ? 'denied_or_timeout' : '';
   }
   if ($dBody === false) {
     $out['error'] = 'resend_unreachable: ' . $dErr;
     tako_ok($out);
   }
   $dJson = json_decode((string)$dBody, true);
   $out['keyValid'] = $dCode >= 200 && $dCode < 300;
   if ($dCode === 401) {
     $out['error'] = 'invalid_api_key';
   } elseif (!$out['keyValid']) {
     $out['error'] = 'resend_http_' . $dCode;
   }
   if ($out['keyValid'] && is_array($dJson)) {
     $out['domainVerified'] = false;
     foreach (($dJson['data'] ?? $dJson) as $d) {
       if (!is_array($d)) continue;
       $name = $d['name'] ?? '';
       $status = $d['status'] ?? 'unknown';
       $out['resendDomains'][] = ['name' => $name, 'status' => $status];
       if ($name === $fromDomain && $status === 'verified') $out['domainVerified'] = true;
     }
   }
   $logFile = __DIR__ . '/data/sendmail-errors.log';
   if (is_file($logFile)) {
     $lines = array_slice(file($logFile, FILE_IGNORE_NEW_LINES | FILE_SKIP_EMPTY_LINES), -6);
     $out['lastSendmailErrors'] = array_map('trim', $lines);
   }
   tako_ok($out);

 default:
   tako_fail('unknown_action', 404);
}