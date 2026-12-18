<?php
/**
 * Phase 3 - Receive Money (customer receipt / other income), Sales Report, Customer Ledger.
 * Included by index.php after sales.php. Ports receive_money.php, sales_report.php, customer_ledger_report.php.
 */

function p3_lit(mysqli $c, $v): string {
    if ($v === null) return 'NULL';
    if (is_int($v) || is_float($v)) return (string)$v;
    return "'" . $c->real_escape_string((string)$v) . "'";
}
function p3_company_name(mysqli $c): string {
    $r = one($c, "SELECT company_name FROM company_profile ORDER BY id ASC LIMIT 1");
    return strtoupper(trim((string)($r['company_name'] ?? '')));
}
function p3_months(mysqli $c): array {
    $out = []; $cur = date('Y-m');
    foreach (rows($c, "SELECT DISTINCT DATE_FORMAT(invoice_date, '%Y-%m') AS ym FROM invoices WHERE invoice_date IS NOT NULL ORDER BY ym DESC") as $r) {
        $ym = (string)$r['ym'];
        if (preg_match('/^\d{4}-\d{2}$/', $ym)) $out[$ym] = date('F Y', strtotime($ym . '-01'));
    }
    if (!isset($out[$cur])) $out = [$cur => date('F Y')] + $out;
    $list = [];
    foreach ($out as $k => $v) $list[] = ['key' => $k, 'label' => $v];
    return $list;
}
function p3_find(array $accts, array $kws, string $prefCat = ''): int {
    foreach ($accts as $a) {
        $n = strtolower(trim((string)$a['account_name'])); $cat = strtolower(trim((string)$a['acc_category']));
        foreach ($kws as $kw) {
            $k = strtolower(trim($kw));
            if ($k !== '' && ($n === $k || strpos($n, $k) !== false) && ($prefCat === '' || $cat === strtolower($prefCat))) return (int)$a['id'];
        }
    }
    foreach ($accts as $a) {
        $n = strtolower(trim((string)$a['account_name']));
        foreach ($kws as $kw) { $k = strtolower(trim($kw)); if ($k !== '' && strpos($n, $k) !== false) return (int)$a['id']; }
    }
    return 0;
}
function p3_next_voucher(mysqli $c, string $year): string {
    $year = preg_replace('/\D/', '', $year); if (strlen($year) !== 4) $year = date('Y');
    $max = 0;
    foreach (rows($c, "SELECT voucher_no FROM receive_money WHERE voucher_no LIKE ?", 's', ['RM' . $year . '%']) as $r) {
        if (preg_match('/^RM' . $year . '(\d+)$/', trim((string)$r['voucher_no']), $m)) $max = max($max, (int)$m[1]);
    }
    return 'RM' . $year . str_pad((string)($max + 1), 4, '0', STR_PAD_LEFT);
}
function p3_rm_posting(mysqli $c, int $rid, int $accId, float $delta, string $side): void {
    if ($rid <= 0 || $accId <= 0 || abs($delta) < 0.0001) return;
    $d = round($delta, 2);
    sx_bal($c, $accId, $d);
    if (sx_has_col($c, 'receive_money_account_postings', 'entry_side')) {
        $st = $c->prepare("INSERT INTO receive_money_account_postings (receive_money_id, account_id, entry_side, amount_delta) VALUES (?,?,?,?)");
        $st->bind_param('iisd', $rid, $accId, $side, $d);
    } else {
        $st = $c->prepare("INSERT INTO receive_money_account_postings (receive_money_id, account_id, amount_delta) VALUES (?,?,?)");
        $st->bind_param('iid', $rid, $accId, $d);
    }
    sx_exec($st, 'Could not log receive money posting'); $st->close();
}

// ---------- RECEIVE MONEY: form data ----------
if ($route === 'receive/init' && $method === 'GET') {
    $accts = rows($conn, "SELECT id, account_code, account_name, acc_category, acc_sub_category, acc_type FROM accounts ORDER BY CASE WHEN account_code IS NULL OR account_code = '' THEN 1 ELSE 0 END ASC, account_code ASC, account_name ASC");
    $bank = []; $inc = [];
    foreach ($accts as $a) {
        $n = strtolower(trim((string)$a['account_name'])); $cat = strtolower(trim((string)$a['acc_category'])); $sub = strtolower(trim((string)$a['acc_sub_category']));
        if (strpos($n, 'bank') !== false || strpos($n, 'cash') !== false || strpos($sub, 'bank') !== false || strpos($sub, 'cash') !== false) $bank[] = $a;
        if ($cat === 'income' || $cat === 'equity' || strpos($n, 'income') !== false || strpos($n, 'sales') !== false || strpos($n, 'capital') !== false) $inc[] = $a;
    }
    if (!$bank) $bank = $accts;
    if (!$inc) $inc = $accts;
    out(['ok' => true, 'data' => [
        'customers' => rows($conn, "SELECT id, customer_name FROM customers ORDER BY customer_name ASC"),
        'invoices'  => rows($conn, "SELECT i.id, i.invoice_no, i.customer_id, i.grand_total, c.customer_name FROM invoices i LEFT JOIN customers c ON c.id = i.customer_id ORDER BY i.id DESC LIMIT 100"),
        'bank_accounts' => $bank, 'income_accounts' => $inc,
        'next_voucher_no' => p3_next_voucher($conn, date('Y')),
        'payment_methods' => ['Bank Transfer', 'UPI', 'Cheque', 'Cash'],
    ]]);
}

if ($route === 'receive' && $method === 'GET') {
    $q = '%' . s($_GET['q'] ?? '') . '%';
    out(['ok' => true, 'data' => rows($conn, "SELECT rm.id, rm.voucher_no, rm.txn_date, rm.entry_type, rm.customer_id, rm.customer_name, rm.from_name, rm.invoice_id, rm.bank_account_id, rm.target_account_id,
            rm.payment_method, rm.reference_no, rm.amount, rm.remarks, b.account_name AS bank_account_name, t.account_name AS target_account_name, i.invoice_no
        FROM receive_money rm
        LEFT JOIN accounts b ON rm.bank_account_id = b.id
        LEFT JOIN accounts t ON rm.target_account_id = t.id
        LEFT JOIN invoices i ON rm.invoice_id = i.id
        WHERE rm.voucher_no LIKE ? OR rm.customer_name LIKE ? OR rm.from_name LIKE ? OR rm.remarks LIKE ? OR rm.reference_no LIKE ?
        ORDER BY rm.txn_date DESC, rm.id DESC LIMIT 300", 'sssss', [$q, $q, $q, $q, $q])]);
}

if ($route === 'receive' && $method === 'POST') {
    $b = body();
    $type = (($b['entry_type'] ?? 'customer_receipt') === 'income') ? 'income' : 'customer_receipt';
    $voucher = s($b['voucher_no'] ?? '');
    $date = sx_ymd(s($b['txn_date'] ?? ''));
    $custId = (int)($b['customer_id'] ?? 0);
    $from = s($b['from_name'] ?? '');
    $invId = (int)($b['invoice_id'] ?? 0);
    $bankId = (int)($b['bank_account_id'] ?? 0);
    $targetId = (int)($b['target_account_id'] ?? 0);
    $method_ = s($b['payment_method'] ?? 'Bank Transfer');
    $ref = s($b['reference_no'] ?? ''); $rem = s($b['remarks'] ?? '');
    $amt = round((float)($b['amount'] ?? 0), 2);
    if ($voucher === '') $voucher = p3_next_voucher($conn, substr($date, 0, 4));
    if ($bankId <= 0) fail('Please select a Bank / Cash account.');
    if ($amt <= 0) fail('Please enter an amount greater than 0.00.');

    $custName = ''; $resTarget = 0; $targetDelta = 0.0; $resFrom = '';
    $accts = rows($conn, "SELECT id, account_name, acc_category FROM accounts");
    if ($type === 'customer_receipt') {
        if ($custId <= 0) fail('Please select a customer for customer receipt.');
        $cr = one($conn, "SELECT id, customer_name FROM customers WHERE id = ? LIMIT 1", 'i', [$custId]);
        if (!$cr) fail('Selected customer was not found.');
        $custName = (string)$cr['customer_name'];
        $resTarget = p3_find($accts, [$custName]);
        if ($resTarget <= 0) $resTarget = p3_find($accts, ['accounts receivable', 'sundry debtors', 'customer'], 'Asset');
        if ($resTarget <= 0) fail('No matching ledger account found in Accounts Master for customer: ' . $custName);
        $targetDelta = -$amt;
    } else {
        if ($targetId <= 0) fail('Please select an Income or Capital ledger account.');
        $resTarget = $targetId; $custId = 0; $invId = 0; $resFrom = $from; $targetDelta = $amt;
    }
    if ($resTarget === $bankId) fail('Bank / Cash account and target ledger account must be different.');

    $conn->begin_transaction();
    try {
        // live table has entry_type ENUM('receipt','income'); the website page sends 'customer_receipt'
        $etype = $type;
        $ct = one($conn, "SELECT COLUMN_TYPE AS t FROM information_schema.columns WHERE table_schema = DATABASE() AND table_name = 'receive_money' AND column_name = 'entry_type'");
        if ($ct && stripos((string)$ct['t'], 'enum(') === 0) $etype = $type === 'income' ? 'income' : 'receipt';
        $vals = [
            'voucher_no' => $voucher, 'txn_date' => $date, 'entry_type' => $etype,
            'customer_id' => $custId > 0 ? $custId : null, 'customer_name' => $custName,
            'invoice_id' => $invId > 0 ? $invId : null, 'bank_account_id' => $bankId, 'target_account_id' => $resTarget,
            'payment_method' => $method_, 'reference_no' => $ref, 'amount' => $amt, 'remarks' => $rem,
        ];
        if (sx_has_col($conn, 'receive_money', 'from_name')) $vals['from_name'] = $resFrom;
        if (sx_has_col($conn, 'receive_money', 'deposit_to_account_id')) $vals['deposit_to_account_id'] = 0;
        if (sx_has_col($conn, 'receive_money', 'created_by')) $vals['created_by'] = (int)$me['id'];
        $cols = implode(', ', array_map(fn($k) => "`$k`", array_keys($vals)));
        $lits = implode(', ', array_map(fn($v) => p3_lit($conn, $v), array_values($vals)));
        sx_ok($conn->query("INSERT INTO receive_money ($cols) VALUES ($lits)"), $conn, 'Failed to save receive money record');
        $rid = (int)$conn->insert_id;
        p3_rm_posting($conn, $rid, $bankId, $amt, 'Debit');
        p3_rm_posting($conn, $rid, $resTarget, $targetDelta, 'Credit');
        $conn->commit();
        out(['ok' => true, 'message' => "Receive Money voucher $voucher saved and linked to accounts.", 'id' => $rid]);
    } catch (Throwable $e) {
        $conn->rollback();
        fail('Failed to save entry: ' . $e->getMessage(), 500);
    }
}

if ($route === 'receive' && $method === 'DELETE') {
    if ($id <= 0) fail('Missing id.');
    $conn->begin_transaction();
    try {
        foreach (rows($conn, "SELECT account_id, amount_delta FROM receive_money_account_postings WHERE receive_money_id = ? FOR UPDATE", 'i', [$id]) as $p) {
            sx_bal($conn, (int)$p['account_id'], -round((float)$p['amount_delta'], 2));
        }
        $st = $conn->prepare("DELETE FROM receive_money_account_postings WHERE receive_money_id = ?");
        $st->bind_param('i', $id); sx_exec($st, 'Could not clear postings'); $st->close();
        $st = $conn->prepare("DELETE FROM receive_money WHERE id = ?");
        $st->bind_param('i', $id); sx_exec($st, 'Delete failed'); $aff = $st->affected_rows; $st->close();
        $conn->commit();
        if ($aff > 0) out(['ok' => true, 'message' => 'Receive money entry deleted and linked account balances reversed.']);
        fail('Receive money record not found.', 404);
    } catch (Throwable $e) {
        $conn->rollback();
        fail('Failed to delete entry: ' . $e->getMessage(), 500);
    }
}

// ---------- SALES REPORT ----------
if ($route === 'reports/sales' && $method === 'GET') {
    $mode = s($_GET['filter_by'] ?? 'all');
    if (!in_array($mode, ['all', 'month', 'date_between', 'product', 'customer'], true)) $mode = 'all';
    $ymOk = fn($v) => (bool)preg_match('/^\d{4}-\d{2}$/', $v);
    $where = []; $types = ''; $params = [];
    $months = p3_months($conn);
    $label = function (string $ym) use ($months) { foreach ($months as $m) if ($m['key'] === $ym) return $m['label']; return $ym; };
    $title = 'Sales Report - All';
    $warning = '';
    $month = s($_GET['month'] ?? ''); $pm = s($_GET['product_month'] ?? ''); $cm = s($_GET['customer_month'] ?? '');
    $from = s($_GET['from_date'] ?? ''); $to = s($_GET['to_date'] ?? '');
    $prod = s($_GET['product'] ?? ''); $cust = (int)($_GET['customer_id'] ?? 0);
    if ($mode === 'month') {
        if ($ymOk($month)) { $where[] = "DATE_FORMAT(i.invoice_date, '%Y-%m') = ?"; $types .= 's'; $params[] = $month; $title = 'Sales Report - ' . $label($month); } else $title = 'Sales Report';
    } elseif ($mode === 'date_between') {
        $f = preg_match('/^\d{4}-\d{2}-\d{2}$/', $from) ? $from : null; $t = preg_match('/^\d{4}-\d{2}-\d{2}$/', $to) ? $to : null;
        if ($f && $t && $f > $t) { [$f, $t] = [$t, $f]; $warning = 'From Date was after To Date, so the date range was swapped automatically.'; }
        if ($f) { $where[] = "DATE(i.invoice_date) >= ?"; $types .= 's'; $params[] = $f; }
        if ($t) { $where[] = "DATE(i.invoice_date) <= ?"; $types .= 's'; $params[] = $t; }
        $dm = fn($d) => date('d/m/Y', strtotime($d));
        $title = $f && $t ? 'Sales Report - ' . $dm($f) . ' to ' . $dm($t) : ($f ? 'Sales Report - From ' . $dm($f) : ($t ? 'Sales Report - Up to ' . $dm($t) : 'Sales Report'));
    } elseif ($mode === 'product') {
        $parts = [];
        if ($prod !== '') { $parts[] = $prod; }
        if ($ymOk($pm)) { $where[] = "DATE_FORMAT(i.invoice_date, '%Y-%m') = ?"; $types .= 's'; $params[] = $pm; $parts[] = $label($pm); }
        $title = $parts ? 'Sales Report - ' . implode(' - ', $parts) : 'Sales Report';
    } elseif ($mode === 'customer') {
        $parts = [];
        if ($cust > 0) {
            $where[] = "i.customer_id = ?"; $types .= 'i'; $params[] = $cust;
            $cn = one($conn, "SELECT customer_name FROM customers WHERE id = ?", 'i', [$cust]);
            if ($cn && trim((string)$cn['customer_name']) !== '') $parts[] = trim((string)$cn['customer_name']);
        }
        if ($ymOk($cm)) { $where[] = "DATE_FORMAT(i.invoice_date, '%Y-%m') = ?"; $types .= 's'; $params[] = $cm; $parts[] = $label($cm); }
        $title = $parts ? 'Sales Report - ' . implode(' - ', $parts) : 'Sales Report - All';
    }
    $prodExpr = "COALESCE(NULLIF(ii.item_description, ''), 'General Item')";
    if ($mode === 'product' && $prod !== '') { $where[] = "LOWER(TRIM($prodExpr)) = LOWER(TRIM(?))"; $types .= 's'; $params[] = $prod; }
    $sql = "SELECT i.id AS invoice_id, i.invoice_no, i.invoice_date, COALESCE(c.customer_name, '') AS customer_name,
                (COALESCE(i.sgst_amount,0) + COALESCE(i.cgst_amount,0) + COALESCE(i.igst_amount,0)) AS invoice_gst,
                COALESCE(i.sub_total, 0) AS invoice_sub, $prodExpr AS product_name,
                COALESCE(ii.qty, 1) AS qty,
                COALESCE(ii.amount, (COALESCE(ii.qty, 1) * COALESCE(ii.rate, i.grand_total, 0)), 0) AS amount
            FROM invoices i LEFT JOIN customers c ON i.customer_id = c.id LEFT JOIN invoice_items ii ON ii.invoice_id = i.id"
        . ($where ? ' WHERE ' . implode(' AND ', $where) : '') . " ORDER BY i.invoice_date ASC, i.id ASC, ii.id ASC";
    $raw = rows($conn, $sql, $types, $params);
    $byInv = [];
    foreach ($raw as $r) $byInv[(string)$r['invoice_id']][] = $r;
    $outRows = []; $tq = 0.0; $ta = 0.0; $tt = 0.0;
    foreach ($byInv as $grp) {
        $gst = round((float)$grp[0]['invoice_gst'], 2); $subDb = round((float)$grp[0]['invoice_sub'], 2);
        $lineSum = 0.0; foreach ($grp as $g) $lineSum += round((float)$g['amount'], 2);
        $denom = $subDb > 0 ? $subDb : $lineSum; $rem = $gst; $n = count($grp);
        foreach ($grp as $ix => $g) {
            $a = round((float)$g['amount'], 2);
            if ($gst == 0.0) $tax = 0.0;
            elseif ($ix === $n - 1) $tax = round($rem, 2);
            elseif ($denom > 0) { $tax = round(($a * $gst) / $denom, 2); $rem = round($rem - $tax, 2); }
            else { $tax = $ix === 0 ? $gst : 0.0; $rem = 0.0; }
            $q = round((float)$g['qty'], 2);
            $outRows[] = ['invoice_id' => (int)$g['invoice_id'], 'invoice_no' => $g['invoice_no'], 'invoice_date' => $g['invoice_date'], 'customer_name' => $g['customer_name'],
                'product_name' => $g['product_name'], 'qty' => $q, 'amount' => $a, 'tax' => $tax, 'total' => round($a + $tax, 2), 'first' => $ix === 0];
            $tq += $q; $ta += $a; $tt += $tax;
        }
    }
    $products = array_column(rows($conn, "SELECT DISTINCT TRIM(item_description) AS n FROM invoice_items WHERE TRIM(COALESCE(item_description,'')) <> '' ORDER BY n ASC"), 'n');
    out(['ok' => true, 'title' => $title, 'warning' => $warning, 'company' => p3_company_name($conn), 'rows' => $outRows,
        'totals' => ['qty' => round($tq, 2), 'amount' => round($ta, 2), 'tax' => round($tt, 2), 'total' => round($ta + $tt, 2)],
        'options' => ['months' => $months, 'products' => $products, 'customers' => rows($conn, "SELECT id, customer_name FROM customers ORDER BY customer_name ASC")]]);
}

// ---------- CUSTOMER LEDGER ----------
if ($route === 'reports/customer-ledger' && $method === 'GET') {
    $hasOpen = sx_has_col($conn, 'customers', 'opening_balance');
    $custs = rows($conn, "SELECT id, customer_name" . ($hasOpen ? ", COALESCE(opening_balance,0) AS opening_bal" : ", 0 AS opening_bal") . " FROM customers ORDER BY customer_name ASC");
    $months = p3_months($conn);
    $curY = (int)date('Y'); $curM = (int)date('n'); $defFyStart = $curM >= 4 ? $curY : $curY - 1;
    $fyKey = fn($y) => sprintf('%d-%02d', $y, ($y + 1) % 100);
    $fys = [];
    foreach (rows($conn, "SELECT DISTINCT CASE WHEN MONTH(invoice_date) >= 4 THEN YEAR(invoice_date) ELSE YEAR(invoice_date) - 1 END AS y FROM invoices WHERE invoice_date IS NOT NULL ORDER BY y DESC") as $r) {
        $y = (int)$r['y']; if ($y >= 2000 && $y <= 2100) $fys[$fyKey($y)] = true;
    }
    $fys[$fyKey($defFyStart)] = true;
    krsort($fys);
    $cid = (int)($_GET['customer_id'] ?? ($custs[0]['id'] ?? 0));
    $period = s($_GET['period_type'] ?? 'fy'); if (!in_array($period, ['fy', 'month'], true)) $period = 'fy';
    $fy = s($_GET['fy'] ?? ''); if (!preg_match('/^\d{4}-\d{2}$/', $fy)) $fy = $fyKey($defFyStart);
    $mon = s($_GET['month'] ?? ''); if (!preg_match('/^\d{4}-\d{2}$/', $mon)) $mon = date('Y-m');
    $custName = ''; $baseOpen = 0.0;
    foreach ($custs as $c) if ((int)$c['id'] === $cid) { $custName = strtoupper(trim((string)$c['customer_name'])); $baseOpen = round((float)$c['opening_bal'], 2); break; }
    if ($period === 'fy') {
        $ys = (int)substr($fy, 0, 4); $start = sprintf('%04d-04-01', $ys); $end = sprintf('%04d-03-31', $ys + 1); $plabel = 'Ledger Account ' . $fy;
    } else {
        $start = $mon . '-01'; $end = date('Y-m-t', strtotime($start)); $plabel = 'Ledger Account - ' . date('F Y', strtotime($start));
    }
    $incl = function (float $grand, float $sub, float $gst): float { return abs($grand) >= 0.005 ? round($grand, 2) : round($sub + $gst, 2); };
    $gstExpr = "(COALESCE(i.sgst_amount,0) + COALESCE(i.cgst_amount,0) + COALESCE(i.igst_amount,0))";
    $preD = 0.0; $preC = 0.0; $entries = [];
    if ($cid > 0) {
        foreach (rows($conn, "SELECT COALESCE(i.grand_total,0) g, COALESCE(i.sub_total,0) s, $gstExpr t FROM invoices i WHERE i.customer_id = ? AND i.invoice_date IS NOT NULL AND DATE(i.invoice_date) < ?", 'is', [$cid, $start]) as $r)
            $preD += $incl((float)$r['g'], (float)$r['s'], (float)$r['t']);
        $groups = [];
        foreach (rows($conn, "SELECT i.id AS invoice_id, DATE(i.invoice_date) AS tx_date, i.invoice_no AS bill_no, COALESCE(ii.qty,0) AS qty,
                COALESCE(ii.amount, (COALESCE(ii.qty,0) * COALESCE(ii.rate, i.grand_total, 0)), 0) AS line_amt,
                COALESCE(i.sub_total,0) AS inv_sub, COALESCE(i.grand_total,0) AS inv_grand, $gstExpr AS inv_gst
            FROM invoices i LEFT JOIN invoice_items ii ON ii.invoice_id = i.id
            WHERE i.customer_id = ? AND i.invoice_date IS NOT NULL AND DATE(i.invoice_date) >= ? AND DATE(i.invoice_date) <= ?
            ORDER BY DATE(i.invoice_date) ASC, i.id ASC, ii.id ASC", 'iss', [$cid, $start, $end]) as $r) $groups[(string)$r['invoice_id']][] = $r;
        foreach ($groups as $g) {
            $ic = $incl((float)$g[0]['inv_grand'], (float)$g[0]['inv_sub'], (float)$g[0]['inv_gst']);
            $ls = 0.0; $q = 0.0; foreach ($g as $x) { $ls += round((float)$x['line_amt'], 2); $q += (float)$x['qty']; }
            $deb = abs($ic) >= 0.005 ? $ic : $ls; $q = round($q, 2);
            $entries[] = ['date' => $g[0]['tx_date'], 'ord' => 1, 'bill_no' => trim((string)$g[0]['bill_no']), 'particulars' => 'Sales', 'qty' => abs($q) > 0.0001 ? $q : null, 'debit' => round($deb, 2), 'credit' => 0.0];
        }
        $pr = one($conn, "SELECT COALESCE(SUM(ip.amount),0) AS v FROM invoice_payments ip INNER JOIN invoices i ON ip.invoice_id = i.id WHERE i.customer_id = ? AND ip.payment_date IS NOT NULL AND DATE(ip.payment_date) < ?", 'is', [$cid, $start]);
        $preC = round((float)($pr['v'] ?? 0), 2);
        foreach (rows($conn, "SELECT DATE(ip.payment_date) AS tx_date, COALESCE(ip.payment_mode,'') AS payment_mode, COALESCE(ip.reference_no,'') AS reference_no, COALESCE(ip.remarks,'') AS remarks, COALESCE(ip.amount,0) AS amt
            FROM invoice_payments ip INNER JOIN invoices i ON ip.invoice_id = i.id
            WHERE i.customer_id = ? AND ip.payment_date IS NOT NULL AND DATE(ip.payment_date) >= ? AND DATE(ip.payment_date) <= ? AND COALESCE(ip.amount,0) <> 0
            ORDER BY DATE(ip.payment_date) ASC, ip.id ASC", 'iss', [$cid, $start, $end]) as $r) {
            $a = round((float)$r['amt'], 2); $mode_ = trim((string)$r['payment_mode']); $ref = trim((string)$r['reference_no']);
            $rm = trim((string)preg_replace('/Combined receipt for invoices\s*:/i', 'Bill No :', trim((string)$r['remarks'])));
            $rm = trim((string)preg_replace('/\(\s*(Bill No\s*:\s*[^)]*)\)/i', '$1', $rm));
            $bill = $mode_ !== '' ? $mode_ : 'Payment';
            $pp = []; if ($rm !== '') $pp[] = $rm; if ($ref !== '') $pp[] = "Ref: $ref";
            $entries[] = ['date' => $r['tx_date'], 'ord' => 2, 'bill_no' => $bill, 'particulars' => $pp ? implode(' - ', $pp) : $bill, 'qty' => null, 'debit' => $a < 0 ? abs($a) : 0.0, 'credit' => $a > 0 ? $a : 0.0];
        }
    }
    usort($entries, fn($a, $b) => strcmp($a['date'], $b['date']) ?: ($a['ord'] <=> $b['ord']));
    $hasPrior = abs($preD) >= 0.005 || abs($preC) >= 0.005;
    $opening = round($hasPrior ? ($preD - $preC) : $baseOpen, 2);
    $run = $opening; $td = $opening > 0 ? $opening : 0.0; $tc = $opening < 0 ? abs($opening) : 0.0; $tq = 0.0;
    foreach ($entries as &$e) {
        $run = round($run + $e['debit'] - $e['credit'], 2);
        $e['balance'] = $run; $td += $e['debit']; $tc += $e['credit']; if ($e['qty'] !== null) $tq += $e['qty'];
    }
    unset($e);
    out(['ok' => true, 'company' => p3_company_name($conn), 'customer_name' => $custName, 'period_label' => $plabel, 'period_start' => $start, 'period_end' => $end,
        'opening_balance' => $opening, 'entries' => $entries,
        'totals' => ['qty' => round($tq, 2), 'debit' => round($td, 2), 'credit' => round($tc, 2), 'closing' => $run],
        'options' => ['customers' => array_map(fn($c) => ['id' => $c['id'], 'customer_name' => $c['customer_name']], $custs), 'months' => $months, 'fys' => array_keys($fys)],
        'selected' => ['customer_id' => $cid, 'period_type' => $period, 'fy' => $fy, 'month' => $mon]]);
}
