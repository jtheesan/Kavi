<?php
/**
 * Kavinesh Polymers - Mobile REST API (v1, phase 1)
 * Place this "api" folder inside your web application folder (next to db.php).
 * It uses the SAME database and the SAME db.php connection as the website,
 * so website and mobile app always show the same live data.
 *
 * Call style:  https://yourdomain.com/kavinesh_invoice/api/index.php?r=<route>[&id=<n>]
 */
require_once __DIR__ . '/../db.php';

header('Content-Type: application/json; charset=utf-8');
header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Headers: Authorization, Content-Type, X-Auth-Token');
header('Access-Control-Allow-Methods: GET, POST, PUT, DELETE, OPTIONS');
if ($_SERVER['REQUEST_METHOD'] === 'OPTIONS') { http_response_code(204); exit; }

mysqli_report(MYSQLI_REPORT_OFF);

function out($data, int $code = 200): void {
    http_response_code($code);
    echo json_encode($data, JSON_UNESCAPED_UNICODE | JSON_PARTIAL_OUTPUT_ON_ERROR);
    exit;
}
function fail(string $msg, int $code = 400): void { out(['ok' => false, 'error' => $msg], $code); }
function body(): array {
    static $b = null;
    if ($b === null) {
        $raw = file_get_contents('php://input');
        $b = json_decode($raw ?: '[]', true);
        if (!is_array($b)) $b = [];
    }
    return $b;
}
function s($v): string { return trim((string)($v ?? '')); }
function rows(mysqli $c, string $sql, string $types = '', array $params = []): array {
    $st = $c->prepare($sql);
    if (!$st) fail('Query error: ' . $c->error, 500);
    if ($types !== '') $st->bind_param($types, ...$params);
    $st->execute();
    $r = $st->get_result();
    $all = $r ? $r->fetch_all(MYSQLI_ASSOC) : [];
    $st->close();
    return $all;
}
function one(mysqli $c, string $sql, string $types = '', array $params = []): ?array {
    $r = rows($c, $sql, $types, $params);
    return $r[0] ?? null;
}
function cnt(mysqli $c, string $sql, string $types = '', array $params = []): int {
    $r = one($c, $sql, $types, $params);
    return $r ? (int)array_values($r)[0] : 0;
}

// ---------- token table (auto-created, does not touch existing tables) ----------
$conn->query("CREATE TABLE IF NOT EXISTS api_tokens (
    id INT AUTO_INCREMENT PRIMARY KEY,
    user_id INT NOT NULL,
    token_hash CHAR(64) NOT NULL,
    device VARCHAR(120) DEFAULT NULL,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    last_used TIMESTAMP NULL DEFAULT NULL,
    UNIQUE KEY uq_token (token_hash),
    KEY idx_user (user_id)
)");

function bearer(): string {
    $h = $_SERVER['HTTP_AUTHORIZATION'] ?? $_SERVER['REDIRECT_HTTP_AUTHORIZATION'] ?? $_SERVER['HTTP_X_AUTH_TOKEN'] ?? '';
    if ($h === '' && function_exists('getallheaders')) {
        foreach (getallheaders() as $k => $v) {
            if (strcasecmp($k, 'Authorization') === 0 || strcasecmp($k, 'X-Auth-Token') === 0) { $h = $v; break; }
        }
    }
    return trim(preg_replace('/^Bearer\s+/i', '', $h));
}
function authUser(mysqli $c): array {
    $t = bearer();
    if ($t === '') fail('Not logged in.', 401);
    $hash = hash('sha256', $t);
    $u = one($c, "SELECT u.id, u.full_name, u.username, u.role FROM api_tokens t JOIN users u ON u.id = t.user_id WHERE t.token_hash = ?", 's', [$hash]);
    if (!$u) fail('Session expired. Please login again.', 401);
    $c->query("UPDATE api_tokens SET last_used = NOW() WHERE token_hash = '" . $c->real_escape_string($hash) . "'");
    return $u;
}

$route  = trim((string)($_GET['r'] ?? ''), '/');
$method = $_SERVER['REQUEST_METHOD'];
$id     = (int)($_GET['id'] ?? 0);

if ($route === '' || $route === 'ping') out(['ok' => true, 'service' => 'kavinesh-mobile-api', 'version' => 1]);

// ---------- LOGIN (same rules as index.php on the website) ----------
if ($route === 'auth/login' && $method === 'POST') {
    $b = body();
    $username = s($b['username'] ?? '');
    $password = s($b['password'] ?? '');
    $row = one($conn, "SELECT id, full_name, password, role FROM users WHERE username = ?", 's', [$username]);
    if (!$row) fail('User not found!', 401);
    if (!password_verify($password, $row['password'])) fail('Invalid password!', 401);
    $token = bin2hex(random_bytes(32));
    $hash  = hash('sha256', $token);
    $dev   = substr(s($b['device'] ?? 'mobile'), 0, 120);
    $st = $conn->prepare("INSERT INTO api_tokens (user_id, token_hash, device) VALUES (?, ?, ?)");
    $uid = (int)$row['id'];
    $st->bind_param('iss', $uid, $hash, $dev);
    $st->execute();
    out(['ok' => true, 'token' => $token, 'user' => ['id' => $uid, 'full_name' => $row['full_name'], 'username' => $username, 'role' => $row['role']]]);
}

// everything below needs a valid token
$me = authUser($conn);

if ($route === 'auth/logout' && $method === 'POST') {
    $st = $conn->prepare("DELETE FROM api_tokens WHERE token_hash = ?");
    $h = hash('sha256', bearer());
    $st->bind_param('s', $h);
    $st->execute();
    out(['ok' => true]);
}
if ($route === 'auth/me') out(['ok' => true, 'user' => $me]);

// ---------- ticket so the app can open website pages already logged in (see web_login.php) ----------
if ($route === 'auth/web-ticket' && $method === 'POST') {
    $conn->query("CREATE TABLE IF NOT EXISTS api_web_tickets (
        id INT AUTO_INCREMENT PRIMARY KEY, user_id INT NOT NULL, ticket_hash CHAR(64) NOT NULL,
        expires_at DATETIME NOT NULL, used TINYINT(1) NOT NULL DEFAULT 0, UNIQUE KEY uq_ticket (ticket_hash))");
    $ticket = bin2hex(random_bytes(24));
    $hash = hash('sha256', $ticket);
    $uid = (int)$me['id'];
    $st = $conn->prepare("INSERT INTO api_web_tickets (user_id, ticket_hash, expires_at) VALUES (?, ?, DATE_ADD(NOW(), INTERVAL 2 MINUTE))");
    $st->bind_param('is', $uid, $hash);
    if (!$st->execute()) fail('Could not create sign-in ticket.', 500);
    out(['ok' => true, 'ticket' => $ticket]);
}

// ---------- COMPANY PROFILE (read) ----------
if ($route === 'company' && $method === 'GET') {
    $r = one($conn, "SELECT * FROM company_profile ORDER BY id ASC LIMIT 1");
    out(['ok' => true, 'data' => $r ?: new stdClass()]);
}

// ---------- DASHBOARD (same queries as dashboard.php) ----------
if ($route === 'dashboard' && $method === 'GET') {
    $sqlOut = "
        SELECT COALESCE(SUM(GREATEST(i.grand_total - COALESCE(p.paid_total, 0), 0)), 0) AS total_outstanding
        FROM invoices i
        LEFT JOIN (
            SELECT invoice_id, SUM(amount) AS paid_total FROM (
                SELECT c.invoice_id, c.allocated_amount AS amount
                FROM collection_receipt_invoices c JOIN invoice_payments ip ON ip.id = c.payment_id
                UNION ALL
                SELECT ip.invoice_id, ip.amount FROM invoice_payments ip
                WHERE NOT EXISTS (SELECT 1 FROM collection_receipt_invoices c WHERE c.payment_id = ip.id)
            ) x GROUP BY invoice_id
        ) p ON p.invoice_id = i.id";
    out(['ok' => true, 'data' => [
        'customers'   => cnt($conn, "SELECT COUNT(*) FROM customers"),
        'suppliers'   => cnt($conn, "SELECT COUNT(*) FROM suppliers"),
        'invoices'    => cnt($conn, "SELECT COUNT(*) FROM invoices"),
        'revenue'     => (float)(one($conn, "SELECT IFNULL(SUM(grand_total),0) s FROM invoices")['s'] ?? 0),
        'outstanding' => (float)(one($conn, $sqlOut)['total_outstanding'] ?? 0),
    ]]);
}

// ---------- GST MASTER ----------
if ($route === 'gst') {
    if ($method === 'GET') {
        $g = one($conn, "SELECT sgst_percent, cgst_percent, igst_percent FROM gst_master WHERE id = 1");
        out(['ok' => true, 'data' => $g ?: ['sgst_percent' => 9, 'cgst_percent' => 9, 'igst_percent' => 18]]);
    }
    if ($method === 'POST' || $method === 'PUT') {
        $b = body();
        $sg = (float)($b['sgst_percent'] ?? 0); $cg = (float)($b['cgst_percent'] ?? 0); $ig = (float)($b['igst_percent'] ?? 0);
        if (one($conn, "SELECT id FROM gst_master WHERE id = 1")) {
            $st = $conn->prepare("UPDATE gst_master SET sgst_percent = ?, cgst_percent = ?, igst_percent = ? WHERE id = 1");
        } else {
            $st = $conn->prepare("INSERT INTO gst_master (sgst_percent, cgst_percent, igst_percent, id) VALUES (?, ?, ?, 1)");
        }
        $st->bind_param('ddd', $sg, $cg, $ig);
        if (!$st->execute()) fail('Error updating GST Master: ' . $st->error, 500);
        out(['ok' => true, 'message' => 'GST Master updated successfully.']);
    }
}

// ---------- GENERIC MASTERS ----------
$masters = [
    'customers' => ['table' => 'customers', 'order' => 'customer_name ASC', 'required' => 'customer_name',
        'fields' => ['customer_name', 'gst_no', 'phone', 'email', 'address'], 'label' => 'Customer',
        'block' => ["SELECT COUNT(*) FROM invoices WHERE customer_id = ?", 'i', 'sales invoice(s) have already been created under this customer']],
    'suppliers' => ['table' => 'suppliers', 'order' => 'supplier_name ASC', 'required' => 'supplier_name',
        'fields' => ['supplier_name', 'gst_no', 'phone', 'email', 'address'], 'label' => 'Supplier',
        'block' => ["SELECT COUNT(*) FROM purchases WHERE supplier_id = ?", 'i', 'purchase record(s) are linked to this supplier']],
    'products'  => ['table' => 'products', 'order' => 'item_description ASC', 'required' => 'item_description',
        'fields' => ['item_description', 'hsn_code', 'unit', 'rate'], 'label' => 'Product', 'num' => ['rate'],
        'block' => ["SELECT COUNT(*) FROM invoice_items WHERE item_description = (SELECT item_description FROM products WHERE id = ?)", 'i', 'invoice item(s) use this product']],
    'units'     => ['table' => 'units', 'order' => 'unit_name ASC', 'required' => 'unit_name',
        'fields' => ['unit_name', 'unit_description'], 'label' => 'Unit',
        'block' => ["SELECT (SELECT COUNT(*) FROM products WHERE unit = (SELECT unit_name FROM units WHERE id = ?)) + (SELECT COUNT(*) FROM invoice_items WHERE unit = (SELECT unit_name FROM units WHERE id = ?))", 'ii', 'product/invoice item(s) use this unit']],
    'users'     => ['table' => 'users', 'order' => 'full_name ASC', 'required' => 'full_name',
        'fields' => ['full_name', 'username', 'role'], 'label' => 'User', 'admin' => true],
];

if (isset($masters[$route])) {
    $m = $masters[$route];
    $t = $m['table'];
    if (!empty($m['admin']) && ($me['role'] ?? '') !== 'Admin') {
        // website lets any logged in user open User Master; keep the same behaviour
    }
    $cols = implode(', ', array_merge(['id'], $m['fields'], $route === 'users' ? ['created_at'] : []));
    if ($method === 'GET') {
        if ($id > 0) {
            $r = one($conn, "SELECT $cols FROM `$t` WHERE id = ?", 'i', [$id]);
            if (!$r) fail('Record not found.', 404);
            out(['ok' => true, 'data' => $r]);
        }
        out(['ok' => true, 'data' => rows($conn, "SELECT $cols FROM `$t` ORDER BY {$m['order']}")]);
    }
    if ($method === 'POST' || $method === 'PUT') {
        $b = body();
        $vals = [];
        foreach ($m['fields'] as $f) $vals[$f] = s($b[$f] ?? '');
        if (($m['num'] ?? []) ) foreach ($m['num'] as $f) $vals[$f] = (float)($b[$f] ?? 0);
        $editId = $id > 0 ? $id : (int)($b['id'] ?? 0);
        if ($route === 'users') {
            $vals['role'] = in_array($vals['role'], ['Staff', 'Admin'], true) ? $vals['role'] : 'Staff';
            $pw = s($b['password'] ?? '');
            if ($vals['full_name'] === '' || $vals['username'] === '') fail('Please enter both Full Name and Username.');
            if ($editId === 0 && $pw === '') fail('Please enter a Password for the new user.');
            if ($editId > 0) {
                if ($pw !== '') {
                    $ph = password_hash($pw, PASSWORD_DEFAULT);
                    $st = $conn->prepare("UPDATE users SET full_name=?, username=?, password=?, role=? WHERE id=?");
                    $st->bind_param('ssssi', $vals['full_name'], $vals['username'], $ph, $vals['role'], $editId);
                } else {
                    $st = $conn->prepare("UPDATE users SET full_name=?, username=?, role=? WHERE id=?");
                    $st->bind_param('sssi', $vals['full_name'], $vals['username'], $vals['role'], $editId);
                }
            } else {
                $ph = password_hash($pw, PASSWORD_DEFAULT);
                $st = $conn->prepare("INSERT INTO users (full_name, username, password, role) VALUES (?,?,?,?)");
                $st->bind_param('ssss', $vals['full_name'], $vals['username'], $ph, $vals['role']);
            }
            if (!$st->execute()) fail('Failed to save user: Username may already exist or database error occurred.');
            out(['ok' => true, 'message' => 'User saved successfully.', 'id' => $editId ?: $st->insert_id]);
        }
        if ($vals[$m['required']] === '' ) {
            $nice = ['customer_name' => 'Customer / Company Name', 'supplier_name' => 'Supplier Name', 'item_description' => 'Item Description', 'unit_name' => 'Unit Name'][$m['required']] ?? $m['required'];
            fail("Please enter $nice.");
        }
        $names = array_keys($vals);
        $types = '';
        foreach ($names as $n) $types .= in_array($n, $m['num'] ?? [], true) ? 'd' : 's';
        $params = array_values($vals);
        if ($editId > 0) {
            $set = implode(', ', array_map(fn($n) => "`$n` = ?", $names));
            $st = $conn->prepare("UPDATE `$t` SET $set WHERE id = ?");
            $st->bind_param($types . 'i', ...array_merge($params, [$editId]));
        } else {
            $ph = implode(', ', array_fill(0, count($names), '?'));
            $st = $conn->prepare("INSERT INTO `$t` (" . implode(', ', array_map(fn($n) => "`$n`", $names)) . ") VALUES ($ph)");
            $st->bind_param($types, ...$params);
        }
        if (!$st->execute()) fail($route === 'units' ? 'Unit name already exists or could not be saved.' : 'Could not save: ' . $st->error);
        out(['ok' => true, 'message' => $m['label'] . ' saved successfully.', 'id' => $editId ?: $st->insert_id]);
    }
    if ($method === 'DELETE') {
        if ($id <= 0) fail('Missing id.');
        if ($route === 'users' && $id === (int)$me['id']) fail('You cannot delete the currently active logged-in user.');
        if (!empty($m['block'])) {
            [$sql, $ty, $what] = $m['block'];
            $n = cnt($conn, $sql, $ty, array_fill(0, strlen($ty), $id));
            if ($n > 0) fail("Cannot delete this {$m['label']} because $n $what.");
        }
        $st = $conn->prepare("DELETE FROM `$t` WHERE id = ?");
        $st->bind_param('i', $id);
        if ($st->execute() && $st->affected_rows > 0) out(['ok' => true, 'message' => $m['label'] . ' deleted successfully.']);
        fail($m['label'] . ' could not be deleted or was not found.');
    }
}

// ---------- ACCOUNTS MASTER (read) ----------
if ($route === 'accounts' && $method === 'GET') {
    out(['ok' => true, 'data' => rows($conn, "SELECT id, account_code, account_name, acc_category, acc_sub_category, acc_type, gst_applicable, opening_balance, current_balance, is_active FROM accounts ORDER BY account_code ASC, account_name ASC")]);
}

// ---------- SALES INVOICES (read) ----------
$paidSub = "(SELECT COALESCE(SUM(x.amt),0) FROM (
        SELECT c.invoice_id, c.allocated_amount AS amt FROM collection_receipt_invoices c JOIN invoice_payments ip ON ip.id = c.payment_id
        UNION ALL
        SELECT ip.invoice_id, ip.amount FROM invoice_payments ip WHERE NOT EXISTS (SELECT 1 FROM collection_receipt_invoices c WHERE c.payment_id = ip.id)
    ) x WHERE x.invoice_id = i.id)";

if ($route === 'invoices' && $method === 'GET') {
    if ($id > 0) {
        $inv = one($conn, "SELECT i.*, c.customer_name, c.gst_no AS customer_gst, c.phone AS customer_phone, c.address AS customer_address, $paidSub AS paid_total
                           FROM invoices i LEFT JOIN customers c ON c.id = i.customer_id WHERE i.id = ?", 'i', [$id]);
        if (!$inv) fail('Invoice not found.', 404);
        $inv['balance'] = max(round((float)$inv['grand_total'] - (float)$inv['paid_total'], 2), 0);
        $inv['items']    = rows($conn, "SELECT * FROM invoice_items WHERE invoice_id = ? ORDER BY id ASC", 'i', [$id]);
        $inv['payments'] = rows($conn, "SELECT * FROM invoice_payments WHERE invoice_id = ? ORDER BY payment_date ASC, id ASC", 'i', [$id]);
        out(['ok' => true, 'data' => $inv]);
    }
    $q = '%' . s($_GET['q'] ?? '') . '%';
    $list = rows($conn, "SELECT i.id, i.invoice_no, i.invoice_date, i.customer_id, c.customer_name, i.grand_total, $paidSub AS paid_total
                         FROM invoices i LEFT JOIN customers c ON c.id = i.customer_id
                         WHERE i.invoice_no LIKE ? OR c.customer_name LIKE ?
                         ORDER BY i.invoice_date DESC, i.id DESC LIMIT 500", 'ss', [$q, $q]);
    foreach ($list as &$r) {
        $r['balance'] = max(round((float)$r['grand_total'] - (float)$r['paid_total'], 2), 0);
        $r['status']  = $r['balance'] <= 0.009 ? 'Paid' : ((float)$r['paid_total'] > 0 ? 'Partial' : 'Unpaid');
    }
    out(['ok' => true, 'data' => $list]);
}

require __DIR__ . '/sales.php';
require __DIR__ . '/phase3.php';

fail('Unknown API route: ' . $route . ' (' . $method . ')', 404);
