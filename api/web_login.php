<?php
/**
 * One-time sign-in bridge used by the mobile app to open the website's own pages
 * (purchase, journal, reports ...) inside the app, already logged in.
 * The app asks the API for a ticket (valid 2 minutes, single use) and loads this page with it.
 * Place in the same "api" folder as index.php.
 */
require_once __DIR__ . '/../db.php';
mysqli_report(MYSQLI_REPORT_OFF);

// Only these website pages can be opened through the bridge.
$allowed = [
    'dashboard.php', 'purchase.php', 'purchase_list.php', 'spend_money.php', 'purchase_report.php',
    'journal_entry.php', 'account_ledger.php', 'accounts.php', 'trial_balance.php', 'profit_loss.php',
    'balance_sheet.php', 'bank_reconciliation.php', 'gst_details_report.php', 'bank_statement.php',
    'company_profile.php', 'sales_collection.php', 'receive_money.php', 'invoice_list.php',
    'print_invoice.php', 'sales_report.php', 'customer_ledger_report.php',
];

$conn->query("CREATE TABLE IF NOT EXISTS api_web_tickets (
    id INT AUTO_INCREMENT PRIMARY KEY,
    user_id INT NOT NULL,
    ticket_hash CHAR(64) NOT NULL,
    expires_at DATETIME NOT NULL,
    used TINYINT(1) NOT NULL DEFAULT 0,
    UNIQUE KEY uq_ticket (ticket_hash)
)");

$ticket = (string)($_GET['ticket'] ?? '');
$to = basename((string)($_GET['to'] ?? 'dashboard.php'));
if (!in_array($to, $allowed, true)) $to = 'dashboard.php';

$fail = function (string $msg) {
    http_response_code(403);
    echo '<!doctype html><meta name="viewport" content="width=device-width, initial-scale=1"><body style="font-family:sans-serif;padding:24px"><h3>' . htmlspecialchars($msg) . '</h3></body>';
    exit;
};
if ($ticket === '') $fail('Missing sign-in ticket.');

$hash = hash('sha256', $ticket);
$st = $conn->prepare("SELECT t.id, u.id AS uid, u.full_name, u.role FROM api_web_tickets t JOIN users u ON u.id = t.user_id WHERE t.ticket_hash = ? AND t.used = 0 AND t.expires_at >= NOW() LIMIT 1");
$st->bind_param('s', $hash);
$st->execute();
$row = $st->get_result()->fetch_assoc();
$st->close();
if (!$row) $fail('Sign-in link expired. Go back and open this screen again.');

$up = $conn->prepare("UPDATE api_web_tickets SET used = 1 WHERE id = ?");
$tid = (int)$row['id'];
$up->bind_param('i', $tid);
$up->execute();
$up->close();
$conn->query("DELETE FROM api_web_tickets WHERE expires_at < DATE_SUB(NOW(), INTERVAL 1 DAY)");

session_regenerate_id(true);
$_SESSION['user_id']   = $row['uid'];
$_SESSION['full_name'] = $row['full_name'];
$_SESSION['role']      = $row['role'];

$base = rtrim(str_replace('\\', '/', dirname(dirname($_SERVER['SCRIPT_NAME']))), '/');
header('Location: ' . $base . '/' . $to);
exit;
