<?php
/**
 * TakoLogs 51.2.1 — TakoCloud : fichiers de l'utilisateur.
 * Même authentification que journal-api.php (jeton de session, en-tête Authorization: Bearer).
 *
 *   GET  files-api.php?action=list&path=Dossier/Sous-dossier   → { items: [{name, type, size, modified}], used, quota }
 *   GET  files-api.php?action=download&path=Dossier/fichier.pdf → contenu du fichier
 *   POST files-api.php (multipart) action=upload, path=Dossier, file=@…  → { item }
 *   POST files-api.php (JSON) {action: "mkdir", path, name}            → { item }
 *   POST files-api.php (JSON) {action: "delete", path}                 → { ok }
 *   POST files-api.php (JSON) {action: "rename", path, name}           → { item }
 *
 * Stockage : data/takocloud/<id utilisateur>/ (hors de toute URL publique : un .htaccess bloque l'accès direct).
 * Limites : 25 Mo par fichier, 200 Mo par compte. Chemins contrôlés : pas de « .. », pas de nom caché, pas de lien.
 */

require __DIR__ . '/db.php';

header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Methods: POST, GET, OPTIONS');
header('Access-Control-Allow-Headers: Content-Type, Authorization');
header('Access-Control-Max-Age: 86400');
if (($_SERVER['REQUEST_METHOD'] ?? '') === 'OPTIONS') {
  http_response_code(204);
  exit;
}

const TC_MAX_FILE = 25 * 1024 * 1024;
const TC_QUOTA = 200 * 1024 * 1024;

function tc_json_body(): array
{
  $ct = $_SERVER['CONTENT_TYPE'] ?? '';
  if (stripos($ct, 'multipart/form-data') !== false) return $_POST;
  $data = json_decode(file_get_contents('php://input') ?: '{}', true);
  return is_array($data) ? $data : [];
}

function tc_token(array $body): string
{
  $hdr = $_SERVER['HTTP_AUTHORIZATION'] ?? ($_SERVER['REDIRECT_HTTP_AUTHORIZATION'] ?? '');
  if (preg_match('/Bearer\s+(\S+)/i', $hdr, $m)) return $m[1];
  return (string)($body['token'] ?? $_GET['token'] ?? '');
}

function tc_user(array $body): array
{
  $token = tc_token($body);
  if ($token === '') tako_fail('missing_token', 401);
  $st = tako_db()->prepare(
    "SELECT u.* FROM sessions s JOIN users u ON u.id = s.user_id WHERE s.token = ? AND s.expires_at > datetime('now')"
  );
  $st->execute([$token]);
  $u = $st->fetch();
  if (!$u) tako_fail('invalid_session', 401);
  return $u;
}

/** Dossier racine de l'utilisateur (créé au besoin, protégé contre l'accès web direct). */
function tc_root(array $u): string
{
  $base = __DIR__ . '/data/takocloud';
  if (!is_dir($base)) {
    mkdir($base, 0750, true);
    file_put_contents($base . '/.htaccess', "Require all denied\nDeny from all\n");
    file_put_contents($base . '/index.html', '');
  }
  $id = preg_replace('/[^A-Za-z0-9_-]/', '', (string)$u['id']);
  if ($id === '') tako_fail('bad_user', 500);
  $root = $base . '/' . $id;
  if (!is_dir($root)) mkdir($root, 0750, true);
  return $root;
}

/** Un nom de fichier ou de dossier sûr (un seul segment). */
function tc_clean_name(string $name): string
{
  $name = trim(str_replace(["\0", '/', '\\'], '', $name));
  if ($name === '' || $name === '.' || $name === '..' || $name[0] === '.' || mb_strlen($name) > 120) tako_fail('invalid_name', 400);
  return $name;
}

/** Chemin relatif contrôlé → chemin absolu dans la racine de l'utilisateur. */
function tc_resolve(string $root, string $rel): string
{
  $rel = trim(str_replace('\\', '/', $rel), '/');
  if ($rel === '') return $root;
  $parts = [];
  foreach (explode('/', $rel) as $seg) {
    if ($seg === '') continue;
    $parts[] = tc_clean_name($seg);
  }
  $abs = $root . '/' . implode('/', $parts);
  // Refuse les liens symboliques sur tout le trajet.
  $walk = $root;
  foreach ($parts as $seg) {
    $walk .= '/' . $seg;
    if (is_link($walk)) tako_fail('invalid_path', 400);
  }
  return $abs;
}

function tc_usage(string $dir): int
{
  $total = 0;
  $it = new RecursiveIteratorIterator(new RecursiveDirectoryIterator($dir, FilesystemIterator::SKIP_DOTS));
  foreach ($it as $f) if ($f->isFile() && !$f->isLink()) $total += $f->getSize();
  return $total;
}

function tc_item(string $abs): array
{
  return [
    'name' => basename($abs),
    'type' => is_dir($abs) ? 'folder' : 'file',
    'size' => is_file($abs) ? filesize($abs) : 0,
    'modified' => filemtime($abs),
  ];
}

function tc_rmtree(string $abs): void
{
  if (is_link($abs) || is_file($abs)) { unlink($abs); return; }
  foreach (scandir($abs) as $n) {
    if ($n === '.' || $n === '..') continue;
    tc_rmtree($abs . '/' . $n);
  }
  rmdir($abs);
}

$method = $_SERVER['REQUEST_METHOD'] ?? '';
$body = $method === 'POST' ? tc_json_body() : [];
$u = tc_user($body);
$root = tc_root($u);
$action = (string)($body['action'] ?? $_GET['action'] ?? 'list');

if ($method === 'GET' && $action === 'download') {
  $abs = tc_resolve($root, (string)($_GET['path'] ?? ''));
  if (!is_file($abs)) tako_fail('not_found', 404);
  header('Content-Type: application/octet-stream');
  header('Content-Length: ' . filesize($abs));
  header('Content-Disposition: attachment; filename="' . rawurlencode(basename($abs)) . '"');
  header('X-Content-Type-Options: nosniff');
  readfile($abs);
  exit;
}

header('Content-Type: application/json; charset=utf-8');

switch ($action) {
  case 'list':
    $abs = tc_resolve($root, (string)($_GET['path'] ?? $body['path'] ?? ''));
    if (!is_dir($abs)) tako_fail('not_found', 404);
    $items = [];
    foreach (scandir($abs) as $n) {
      if ($n === '.' || $n === '..' || $n[0] === '.' || is_link($abs . '/' . $n)) continue;
      $items[] = tc_item($abs . '/' . $n);
    }
    tako_ok(['items' => $items, 'used' => tc_usage($root), 'quota' => TC_QUOTA]);
    break;

  case 'upload':
    if ($method !== 'POST' || !isset($_FILES['file'])) tako_fail('missing_file', 400);
    $f = $_FILES['file'];
    if ($f['error'] !== UPLOAD_ERR_OK) tako_fail('upload_failed', 400);
    if ($f['size'] > TC_MAX_FILE) tako_fail('file_too_large', 413);
    if (tc_usage($root) + $f['size'] > TC_QUOTA) tako_fail('quota_exceeded', 413);
    $dir = tc_resolve($root, (string)($body['path'] ?? ''));
    if (!is_dir($dir)) tako_fail('not_found', 404);
    $name = tc_clean_name((string)($body['name'] ?? $f['name']));
    // Pas de scripts exécutables côté serveur, même si le dossier est protégé.
    if (preg_match('/\.(php\d?|phtml|phar|cgi|pl|py|sh|htaccess)$/i', $name)) $name .= '.txt';
    $dest = $dir . '/' . $name;
    $i = 1;
    $stem = pathinfo($name, PATHINFO_FILENAME);
    $ext = pathinfo($name, PATHINFO_EXTENSION);
    while (file_exists($dest)) {
      $dest = $dir . '/' . $stem . ' (' . (++$i) . ')' . ($ext !== '' ? '.' . $ext : '');
    }
    if (!move_uploaded_file($f['tmp_name'], $dest)) tako_fail('upload_failed', 500);
    tako_ok(['item' => tc_item($dest)]);
    break;

  case 'mkdir':
    $dir = tc_resolve($root, (string)($body['path'] ?? ''));
    if (!is_dir($dir)) tako_fail('not_found', 404);
    $dest = $dir . '/' . tc_clean_name((string)($body['name'] ?? ''));
    if (file_exists($dest)) tako_fail('exists', 409);
    mkdir($dest, 0750);
    tako_ok(['item' => tc_item($dest)]);
    break;

  case 'rename':
    $abs = tc_resolve($root, (string)($body['path'] ?? ''));
    if ($abs === $root || !file_exists($abs)) tako_fail('not_found', 404);
    $dest = dirname($abs) . '/' . tc_clean_name((string)($body['name'] ?? ''));
    if (file_exists($dest)) tako_fail('exists', 409);
    rename($abs, $dest);
    tako_ok(['item' => tc_item($dest)]);
    break;

  case 'delete':
    $abs = tc_resolve($root, (string)($body['path'] ?? ''));
    if ($abs === $root) tako_fail('invalid_path', 400);
    if (!file_exists($abs)) tako_fail('not_found', 404);
    tc_rmtree($abs);
    tako_ok(['ok' => true]);
    break;

  default:
    tako_fail('unknown_action', 400);
}
