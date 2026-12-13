<?php
/**
 * TakoLogs v30 — Journal sync API (SQLite backend)
 * Endpoints (token in header Authorization: Bearer or JSON body):
 *   GET  journal-api.php?token=...            → fetch user journal
 *   POST journal-api.php  {token, journal, updatedAt} → save/merge journal
 */

require __DIR__ . '/db.php';

header('Content-Type: application/json; charset=utf-8');
header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Methods: POST, GET, OPTIONS');
header('Access-Control-Allow-Headers: Content-Type, Authorization');
header('Access-Control-Max-Age: 86400');
if (($_SERVER['REQUEST_METHOD'] ?? '') === 'OPTIONS') {
  http_response_code(204);
  exit;
}

function auth_token(): string
{
  $hdr = $_SERVER['HTTP_AUTHORIZATION'] ?? '';
  if (preg_match('/Bearer\s+(\S+)/i', $hdr, $m)) return $m[1];
  $data = tako_body();
  return (string)($data['token'] ?? $_GET['token'] ?? '');
}

function require_user(?array $body = null): array
{
  $token = auth_token();
  if ($token === '' && is_array($body)) {
    $token = (string)($body['token'] ?? '');
  }
  if ($token === '') tako_fail('missing_token', 401);
  $db = tako_db();
  $st = $db->prepare(
    "SELECT u.* FROM sessions s JOIN users u ON u.id = s.user_id WHERE s.token = ? AND s.expires_at > datetime('now')"
  );
  $st->execute([$token]);
  $u = $st->fetch();
  if (!$u) tako_fail('invalid_session', 401);
  return $u;
}

switch ($_SERVER['REQUEST_METHOD'] ?? '') {
  case 'GET':
    $u = require_user();
    $db = tako_db();
    $st = $db->prepare('SELECT data, updated_at FROM journal WHERE user_id = ?');
    $st->execute([$u['id']]);
    $row = $st->fetch();
    if (!$row) {
      $db->prepare('INSERT INTO journal (user_id, data) VALUES (?, "{}")')->execute([$u['id']]);
      tako_ok(['journal' => new stdClass(), 'updatedAt' => 0]);
    }
    tako_ok(['journal' => json_decode($row['data'], true), 'updatedAt' => (int)$row['updated_at']]);
    break;

  case 'POST':
    $raw = file_get_contents('php://input');
    $data = json_decode($raw ?: '{}', true);
    if (!is_array($data)) $data = $_POST;
    $u = require_user($data);
    $journal = $data['journal'] ?? null;
    $clientUpdatedAt = (int)($data['updatedAt'] ?? 0);
    if (!is_array($journal) && !is_object($journal)) {
      tako_fail('invalid_journal', 400);
    }
    $db = tako_db();
    $st = $db->prepare('SELECT data, updated_at FROM journal WHERE user_id = ?');
    $st->execute([$u['id']]);
    $row = $st->fetch();
    $now = time();

    if (!$row) {
      // First save → store as-is
      $db->prepare('INSERT INTO journal (user_id, data, updated_at) VALUES (?, ?, ?)')
        ->execute([$u['id'], json_encode($journal, JSON_UNESCAPED_UNICODE), $now]);
      tako_ok(['journal' => $journal, 'updatedAt' => $now, 'merged' => false]);
    }

    $serverUpdatedAt = (int)$row['updated_at'];
    $serverJournal = json_decode($row['data'], true) ?: [];

    // Conflict resolution: client newer (or equal) → overwrite server.
    // Client older than server → merge server-authored winning entries (by id),
    // but keep client's additions.
    if ($clientUpdatedAt >= $serverUpdatedAt) {
      $db->prepare('UPDATE journal SET data = ?, updated_at = ? WHERE user_id = ?')
        ->execute([json_encode($journal, JSON_UNESCAPED_UNICODE), $now, $u['id']]);
      tako_ok(['journal' => $journal, 'updatedAt' => $now, 'merged' => false]);
    }

    // Merge strategy: per-item by id. Server rows win on conflict,
    // client-only rows are preserved.
    $merged = merge_journals($serverJournal, (array)$journal);
    $db->prepare('UPDATE journal SET data = ?, updated_at = ? WHERE user_id = ?')
      ->execute([json_encode($merged, JSON_UNESCAPED_UNICODE), $now, $u['id']]);
    tako_ok(['journal' => $merged, 'updatedAt' => $now, 'merged' => true]);
    break;

  default:
    tako_fail('method_not_allowed', 405);
}

function merge_journals(array $base, array $incoming): array
{
  // TakoLogs iOS : les sessions supprimées (liste "deleted") ne doivent pas revenir à la synchro suivante.
  $deleted = array_values(array_unique(array_merge(
    is_array($base['deleted'] ?? null) ? $base['deleted'] : [],
    is_array($incoming['deleted'] ?? null) ? $incoming['deleted'] : []
  )));
  unset($base['deleted'], $incoming['deleted']);
  $out = $base;
  foreach ($incoming as $key => $value) {
    if (!isset($out[$key])) {
      $out[$key] = $value;
      continue;
    }
    if (is_array($base[$key]) && is_array($value) && array_is_list($base[$key]) && array_is_list($value)) {
      // Merge lists of objects by 'id' (experiences, tolerances)
      $byId = [];
      foreach ($base[$key] as $item) {
        if (is_array($item) && isset($item['id'])) $byId[$item['id']] = $item;
      }
      foreach ($value as $item) {
        if (is_array($item) && isset($item['id'])) {
          $byId[$item['id']] = $item; // incoming wins
        } else {
          $byId[] = $item;
        }
      }
      $out[$key] = array_values($byId);
    } elseif (is_array($base[$key]) && is_array($value) && array_is_list($base[$key]) && !array_is_list($value)) {
      $out[$key] = $value;
    } else {
      $out[$key] = $value;
    }
  }
  if ($deleted) {
    $gone = array_flip(array_map('strval', $deleted));
    foreach (['experiences'] as $k) {
      if (isset($out[$k]) && is_array($out[$k])) {
        $out[$k] = array_values(array_filter($out[$k], fn($e) => !(is_array($e) && isset($e['id']) && isset($gone[(string)$e['id']]))));
      }
    }
    $out['deleted'] = array_slice($deleted, -5000);
  }
  return $out;
}