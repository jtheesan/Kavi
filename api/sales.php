<?php
/**
 * Phase 2 - Sales: invoice create / edit / delete, customer receipts.
 * Included by index.php. Ports the posting rules of create_invoice.php, edit_invoice.php,
 * invoice_list.php (delete) and sales_collection.php (record / delete receipt).
 */

// ---------- helpers ----------
function sx_ok(bool $r, mysqli $c, string $what): void {
    if (!$r) throw new Exception($what . ': ' . $c->error);
}
function sx_exec(mysqli_stmt $st, string $what): void {
    if (!$st->execute()) { $e = $st->error; $st->close(); throw new Exception($what . ': ' . $e); }
}
function sx_has_col(mysqli $c, string $t, string $col): bool {
    static $cache = [];
    $k = "$t.$col";
    if (!isset($cache[$k])) {
        $cache[$k] = cnt($c, "SELECT COUNT(*) FROM information_schema.columns WHERE table_schema = DATABASE() AND table_name = ? AND column_name = ?", 'ss', [$t, $col]) > 0;
    }
    return $cache[$k];
}
function sx_accounts(mysqli $c): array {
    return rows($c, "SELECT id, account_code, account_name, acc_category, acc_sub_category, acc_type, opening_balance FROM accounts ORDER BY account_name ASC");
}
function sx_is_sales_acc(array $a): bool {
    $name = strtolower(trim((string)($a['account_name'] ?? '')));
    $cat  = strtolower(trim((string)($a['acc_category'] ?? '')));
    $sub  = strtolower(trim((string)($a['acc_sub_category'] ?? '')));
    $type = strtolower(trim((string)($a['acc_type'] ?? '')));
    $named = strpos($name, 'sales') !== false;
    return $cat === 'sales' || $sub === 'sales' || $type === 'sales' || (($cat === 'income' || $type === 'revenue') && $named);
}
function sx_find(array $accts, array $kws, string $prefCat = ''): int {
    foreach ($accts as $a) {
        $n = strtolower(trim((string)$a['account_name'])); $cat = strtolower(trim((string)$a['acc_category']));
        if (strpos($n, 'input') !== false) continue; // sales never posts to purchase-side "Input" accounts
        foreach ($kws as $kw) {
            $k = strtolower($kw);
            if (($n === $k || strpos($n, $k) !== false) && ($prefCat === '' || $cat === strtolower($prefCat))) return (int)$a['id'];
        }
    }
    foreach ($accts as $a) {
        $n = strtolower(trim((string)$a['account_name']));
        if (strpos($n, 'input') !== false) continue;
        foreach ($kws as $kw) if (strpos($n, strtolower($kw)) !== false) return (int)$a['id'];
    }
    return 0;
}
function sx_by_code(array $accts, string $code): int {
    foreach ($accts as $a) if (trim((string)$a['account_code']) === trim($code)) return (int)$a['id'];
    return 0;
}
function sx_ensure(mysqli $c, array &$accts, string $code, string $name, string $cat, string $type, array $kws): int {
    $id = sx_by_code($accts, $code);
    if ($id <= 0) $id = sx_find($accts, $kws);
    if ($id > 0) return $id;
    $gst = 'Applicable'; $zero = 0.00;
    $st = $c->prepare("INSERT INTO accounts (account_code, acc_category, account_name, acc_type, gst_applicable, opening_balance) VALUES (?,?,?,?,?,?)");
    $st->bind_param('sssssd', $code, $cat, $name, $type, $gst, $zero);
    sx_exec($st, 'Could not create ledger account ' . $name);
    $new = (int)$st->insert_id; $st->close();
    $accts[] = ['id' => $new, 'account_code' => $code, 'account_name' => $name, 'acc_category' => $cat, 'acc_sub_category' => 'Current Liability', 'acc_type' => $type, 'opening_balance' => 0];
    return $new;
}
function sx_bal(mysqli $c, int $accId, float $delta): void {
    if ($accId <= 0 || abs($delta) < 0.0001) return;
    $d = round($delta, 2);
    $st = $c->prepare("UPDATE accounts SET opening_balance = ROUND(COALESCE(opening_balance, 0) + ?, 2) WHERE id = ?");
    $st->bind_param('di', $d, $accId);
    sx_exec($st, 'Account balance update failed'); $st->close();
}
function sx_post(mysqli $c, int $invId, int $accId, float $amt, string $side): void {
    if ($invId <= 0 || $accId <= 0 || abs($amt) < 0.0001) return;
    $amt = round($amt, 2);
    sx_bal($c, $accId, $amt);
    if (sx_has_col($c, 'sales_invoice_account_postings', 'entry_side')) {
        $st = $c->prepare("INSERT INTO sales_invoice_account_postings (invoice_id, account_id, amount_delta, entry_side) VALUES (?,?,?,?)");
        $st->bind_param('iids', $invId, $accId, $amt, $side);
    } else {
        $st = $c->prepare("INSERT INTO sales_invoice_account_postings (invoice_id, account_id, amount_delta) VALUES (?,?,?)");
        $st->bind_param('iid', $invId, $accId, $amt);
    }
    sx_exec($st, 'Invoice posting failed'); $st->close();
}
/** Reverse every logged posting of an invoice (falls back to the legacy method for old invoices). Returns previous sales account id. */
function sx_reverse(mysqli $c, int $invId): int {
    $accts = sx_accounts($c);
    $prevSales = 0; $logged = false;
    $posts = rows($c, "SELECT id, account_id, amount_delta FROM sales_invoice_account_postings WHERE invoice_id = ? ORDER BY id ASC FOR UPDATE", 'i', [$invId]);
    foreach ($posts as $p) {
        $logged = true;
        $accId = (int)$p['account_id']; $delta = round((float)$p['amount_delta'], 2);
        if ($prevSales === 0 && $accId > 0 && $delta > 0) {
            foreach ($accts as $a) if ((int)$a['id'] === $accId && strtolower((string)$a['acc_category']) === 'income') { $prevSales = $accId; break; }
        }
        sx_bal($c, $accId, -$delta);
    }
    if ($logged) {
        $st = $c->prepare("DELETE FROM sales_invoice_account_postings WHERE invoice_id = ?");
        $st->bind_param('i', $invId); sx_exec($st, 'Could not clear postings'); $st->close();
        return $prevSales;
    }
    // legacy invoices created before the posting log existed
    $inv = one($c, "SELECT sub_total, sgst_amount, cgst_amount, igst_amount, grand_total FROM invoices WHERE id = ? FOR UPDATE", 'i', [$invId]);
    if (!$inv) return 0;
    $sub = round((float)$inv['sub_total'], 2);
    $sg = round((float)$inv['sgst_amount'], 2); $cg = round((float)$inv['cgst_amount'], 2); $ig = round((float)$inv['igst_amount'], 2);
    $gt = round((float)$inv['grand_total'], 2);
    if ($sub > 0) { $id = sx_find($accts, ['sales account', 'sales revenue', 'sales'], 'Income'); if ($id > 0) { sx_bal($c, $id, -$sub); $prevSales = $id; } }
    if ($sg > 0) { $id = sx_find($accts, ['2-1002', 'output sgst payable', 'output sgst', 'sgst']); if ($id > 0) sx_bal($c, $id, -$sg); }
    if ($cg > 0) { $id = sx_find($accts, ['2-1003', 'output cgst payable', 'output cgst', 'cgst']); if ($id > 0) sx_bal($c, $id, -$cg); }
    if ($ig > 0) { $id = sx_find($accts, ['2-1004', 'output igst payable', 'output igst', 'igst']); if ($id > 0) sx_bal($c, $id, -$ig); }
    if ($gt > 0) { $id = sx_find($accts, ['1-1004', 'accounts receivable (sundry debtors)', 'accounts receivable']); if ($id > 0) sx_bal($c, $id, -$gt); }
    return $prevSales;
}
function sx_next_no(mysqli $c, string $prefix = 'KPPL'): string {
    $year = date('Y'); $max = 0;
    foreach (rows($c, "SELECT invoice_no FROM invoices WHERE invoice_no LIKE ?", 's', [$prefix . '/' . $year . '/%']) as $r) {
        if (preg_match('/^' . preg_quote($prefix, '/') . '\/' . $year . '\/(\d+)$/', trim((string)$r['invoice_no']), $m)) $max = max($max, (int)$m[1]);
    }
    return sprintf('%s/%s/%03d', $prefix, $year, $max + 1);
}
function sx_deposit_accounts(mysqli $c): array {
    $list = rows($c, "SELECT id, account_code, account_name, acc_category, acc_type, opening_balance FROM accounts
        ORDER BY CASE WHEN UPPER(account_name) LIKE '%HDFC%' OR UPPER(acc_category) LIKE '%HDFC%' THEN 0
                      WHEN UPPER(acc_category) LIKE '%BANK%' OR UPPER(acc_type) LIKE '%BANK%' THEN 1 ELSE 2 END ASC, account_name ASC");
    $def = 0;
    foreach ($list as $a) if (stripos($a['account_name'], 'HDFC') !== false || stripos($a['acc_category'], 'HDFC') !== false) { $def = (int)$a['id']; break; }
    if ($def === 0 && $list) $def = (int)$list[0]['id'];
    return [$list, $def];
}
function sx_paid_total(mysqli $c, int $invId): float {
    $a = (float)(one($c, "SELECT COALESCE(SUM(allocated_amount),0) AS v FROM collection_receipt_invoices WHERE invoice_id = ?", 'i', [$invId])['v'] ?? 0);
    $b = (float)(one($c, "SELECT COALESCE(SUM(ip.amount),0) AS v FROM invoice_payments ip WHERE ip.invoice_id = ? AND NOT EXISTS (SELECT 1 FROM collection_receipt_invoices x WHERE x.payment_id = ip.id)", 'i', [$invId])['v'] ?? 0);
    return round($a + $b, 2);
}
function sx_ymd(string $d): string {
    $dt = DateTime::createFromFormat('Y-m-d', $d);
    if (!$dt || $dt->format('Y-m-d') !== $d) fail('Please enter a valid date.');
    return $d;
}
function sx_gst_defaults(mysqli $c): array {
    $g = one($c, "SELECT sgst_percent, cgst_percent, igst_percent FROM gst_master WHERE id = 1");
    return [
        $g ? (float)$g['sgst_percent'] : 9.0,
        $g ? (float)$g['cgst_percent'] : 9.0,
        ($g && $g['igst_percent'] !== null) ? (float)$g['igst_percent'] : 18.0,
    ];
}

// ---------- INIT DATA for the invoice / receipt forms ----------
if ($route === 'sales/init' && $method === 'GET') {
    $accts = sx_accounts($conn);
    $salesAccts = array_values(array_filter($accts, 'sx_is_sales_acc'));
    $defSales = sx_find($salesAccts, ['sales account', 'sales revenue', 'sales']);
    if ($defSales <= 0 && $salesAccts) $defSales = (int)$salesAccts[0]['id'];
    [$dep, $defDep] = sx_deposit_accounts($conn);
    [$sg, $cg, $ig] = sx_gst_defaults($conn);
    $units = array_column(rows($conn, "SELECT unit_name FROM units ORDER BY unit_name ASC"), 'unit_name');
    out(['ok' => true, 'data' => [
        'customers' => rows($conn, "SELECT id, customer_name FROM customers ORDER BY customer_name ASC"),
        'products'  => rows($conn, "SELECT id, item_description, hsn_code, unit, rate FROM products ORDER BY item_description ASC"),
        'units'     => $units ?: ['Kgs', 'Pcs', 'Bags', 'Tons'],
        'gst'       => ['sgst' => $sg, 'cgst' => $cg, 'igst' => $ig],
        'sales_accounts' => $salesAccts, 'default_sales_account_id' => $defSales,
        'deposit_accounts' => $dep, 'default_deposit_account_id' => $defDep,
        'next_invoice_no' => sx_next_no($conn),
        'payment_modes' => ['Cash', 'NEFT / RTGS', 'UPI', 'Cheque', 'Card'],
    ]]);
}

// ---------- DATA to pre-fill the edit form ----------
if ($route === 'invoices/edit-data' && $method === 'GET') {
    $inv = one($conn, "SELECT * FROM invoices WHERE id = ?", 'i', [$id]);
    if (!$inv) fail('Invoice not found.', 404);
    $inv['items'] = rows($conn, "SELECT item_description, hsn_code, qty, unit, rate, amount FROM invoice_items WHERE invoice_id = ? ORDER BY id ASC", 'i', [$id]);
    $inv['gst_mode'] = (float)$inv['igst_amount'] > 0 ? 'igst' : 'cgst_sgst';
    $accts = sx_accounts($conn); $sales = 0;
    foreach (rows($conn, "SELECT account_id, amount_delta FROM sales_invoice_account_postings WHERE invoice_id = ? ORDER BY id ASC", 'i', [$id]) as $p) {
        if ((float)$p['amount_delta'] > 0) foreach ($accts as $a) if ((int)$a['id'] === (int)$p['account_id'] && strtolower((string)$a['acc_category']) === 'income') { $sales = (int)$a['id']; break 2; }
    }
    $inv['sales_account_id'] = $sales;
    out(['ok' => true, 'data' => $inv]);
}

// ---------- CREATE / UPDATE INVOICE ----------
if ($route === 'invoices' && ($method === 'POST' || $method === 'PUT')) {
    $b = body();
    $editId = $id > 0 ? $id : 0;
    $invNo = s($b['invoice_no'] ?? '');
    $invDate = sx_ymd(s($b['invoice_date'] ?? ''));
    $custId = (int)($b['customer_id'] ?? 0);
    $vehicle = s($b['vehicle_no'] ?? '');
    $mode = (($b['gst_mode'] ?? 'cgst_sgst') === 'igst') ? 'igst' : 'cgst_sgst';
    if ($custId <= 0 || !one($conn, "SELECT id FROM customers WHERE id = ?", 'i', [$custId])) fail('Please select a customer.');

    $items = [];
    foreach (($b['items'] ?? []) as $it) {
        $desc = s($it['item_description'] ?? '');
        if ($desc === '') continue;
        $qty = (int)($it['qty'] ?? 0); $rate = (float)($it['rate'] ?? 0);
        if ($qty <= 0) fail("Quantity must be at least 1 for item: $desc");
        $items[] = ['desc' => $desc, 'hsn' => s($it['hsn_code'] ?? ''), 'qty' => $qty, 'unit' => s($it['unit'] ?? ''), 'rate' => $rate, 'amount' => round($qty * $rate, 2)];
    }
    if (!$items) fail('Please add at least one item.');

    [$dSg, $dCg, $dIg] = sx_gst_defaults($conn);
    $sub = round(array_sum(array_column($items, 'amount')), 2);
    if ($mode === 'igst') { $sgP = 0.0; $cgP = 0.0; $sgA = 0.0; $cgA = 0.0; $igP = $dIg; $igA = round($sub * $igP / 100, 2); }
    else { $sgP = $dSg; $cgP = $dCg; $sgA = round($sub * $sgP / 100, 2); $cgA = round($sub * $cgP / 100, 2); $igP = 0.0; $igA = 0.0; }
    $grand = round($sub + $sgA + $cgA + $igA);
    $createdBy = (int)$me['id'];

    $conn->begin_transaction();
    try {
        $accts = sx_accounts($conn);
        $revSales = 0;
        if ($editId > 0) {
            if (!one($conn, "SELECT id FROM invoices WHERE id = ? FOR UPDATE", 'i', [$editId])) throw new Exception('Invoice not found.');
            $revSales = sx_reverse($conn, $editId);
            $st = $conn->prepare("UPDATE invoices SET invoice_no=?, invoice_date=?, customer_id=?, vehicle_no=?, sub_total=?, sgst_percent=?, sgst_amount=?, cgst_percent=?, cgst_amount=?, igst_percent=?, igst_amount=?, grand_total=? WHERE id=?");
            $st->bind_param('ssisddddddddi', $invNo, $invDate, $custId, $vehicle, $sub, $sgP, $sgA, $cgP, $cgA, $igP, $igA, $grand, $editId);
            sx_exec($st, 'Failed to update invoice'); $st->close();
            $st = $conn->prepare("DELETE FROM invoice_items WHERE invoice_id = ?");
            $st->bind_param('i', $editId); sx_exec($st, 'Could not replace items'); $st->close();
            $invId = $editId;
        } else {
            if ($invNo === '') $invNo = sx_next_no($conn);
            $st = $conn->prepare("INSERT INTO invoices (invoice_no, invoice_date, customer_id, vehicle_no, sub_total, sgst_percent, sgst_amount, cgst_percent, cgst_amount, igst_percent, igst_amount, grand_total, created_by) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?)");
            $st->bind_param('ssisddddddddi', $invNo, $invDate, $custId, $vehicle, $sub, $sgP, $sgA, $cgP, $cgA, $igP, $igA, $grand, $createdBy);
            sx_exec($st, 'Error generating invoice (invoice number may already exist)');
            $invId = (int)$st->insert_id; $st->close();
        }
        if ($invNo === '') throw new Exception('Invoice number is required.');

        $st = $conn->prepare("INSERT INTO invoice_items (invoice_id, item_description, hsn_code, qty, unit, rate, amount) VALUES (?,?,?,?,?,?,?)");
        foreach ($items as $it) {
            $q = (float)$it['qty'];
            $st->bind_param('issdsdd', $invId, $it['desc'], $it['hsn'], $q, $it['unit'], $it['rate'], $it['amount']);
            if (!$st->execute()) { $e = $st->error; $st->close(); throw new Exception('Error saving invoice item: ' . $e); }
        }
        $st->close();

        // ----- account postings (same as the website) -----
        $salesAccts = array_values(array_filter($accts, 'sx_is_sales_acc'));
        $selSales = (int)($b['sales_account_id'] ?? 0);
        if ($selSales <= 0) {
            $selSales = $revSales > 0 ? $revSales : sx_find($salesAccts, ['sales account', 'sales revenue', 'sales']);
            if ($selSales <= 0 && $salesAccts) $selSales = (int)$salesAccts[0]['id'];
        }
        $salesId = $selSales > 0 ? $selSales : sx_ensure($conn, $accts, 'ACC-SLS', 'Sales Account', 'Income', 'Revenue', ['sales account', 'sales revenue', 'sales']);
        sx_post($conn, $invId, $salesId, $sub, 'Credit');
        if ($sgA > 0) sx_post($conn, $invId, sx_ensure($conn, $accts, '2-1002', 'Output SGST Payable', 'Liability', 'Credit', ['output sgst payable', 'output sgst']), $sgA, 'Credit');
        if ($cgA > 0) sx_post($conn, $invId, sx_ensure($conn, $accts, '2-1003', 'Output CGST Payable', 'Liability', 'Credit', ['output cgst payable', 'output cgst']), $cgA, 'Credit');
        if ($igA > 0) sx_post($conn, $invId, sx_ensure($conn, $accts, '2-1004', 'Output IGST Payable', 'Liability', 'Credit', ['output igst payable', 'output igst']), $igA, 'Credit');
        $ar = sx_ensure($conn, $accts, '1-1004', 'Accounts Receivable (Sundry Debtors)', 'Asset', 'Receivable', ['accounts receivable (sundry debtors)', 'accounts receivable']);
        if ($grand > 0) sx_post($conn, $invId, $ar, (float)$grand, 'Debit');

        $conn->commit();
        out(['ok' => true, 'message' => $editId > 0 ? 'Invoice updated.' : 'Invoice issued.', 'id' => $invId, 'invoice_no' => $invNo, 'grand_total' => $grand]);
    } catch (Throwable $e) {
        $conn->rollback();
        fail(($editId > 0 ? 'Error amending invoice: ' : '') . $e->getMessage(), 500);
    }
}

// ---------- DELETE INVOICE ----------
if ($route === 'invoices' && $method === 'DELETE') {
    if ($id <= 0) fail('Missing id.');
    // Safety (app only): the website leaves receipts orphaned when an invoice with receipts is deleted.
    $np = cnt($conn, "SELECT COUNT(*) FROM invoice_payments WHERE invoice_id = ?", 'i', [$id])
        + cnt($conn, "SELECT COUNT(*) FROM collection_receipt_invoices WHERE invoice_id = ?", 'i', [$id]);
    if ($np > 0) fail('Cannot delete this invoice because receipts are recorded against it. Delete the receipt(s) first.');
    $conn->begin_transaction();
    try {
        sx_reverse($conn, $id);
        $st = $conn->prepare("DELETE FROM invoice_items WHERE invoice_id = ?");
        $st->bind_param('i', $id); sx_exec($st, 'Delete items failed'); $st->close();
        $st = $conn->prepare("DELETE FROM invoices WHERE id = ?");
        $st->bind_param('i', $id); sx_exec($st, 'Delete invoice failed'); $aff = $st->affected_rows; $st->close();
        $conn->commit();
        if ($aff > 0) out(['ok' => true, 'message' => 'Invoice deleted and linked account balances updated successfully.']);
        fail('Invoice was not found or already deleted.', 404);
    } catch (Throwable $e) {
        $conn->rollback();
        fail('Failed to delete invoice: ' . $e->getMessage(), 500);
    }
}

// ---------- RECEIPTS (Sales Collection) ----------
if ($route === 'payments' && $method === 'GET') {
    $q = '%' . s($_GET['q'] ?? '') . '%';
    out(['ok' => true, 'data' => rows($conn, "SELECT ip.id, ip.invoice_id, ip.payment_date, ip.amount, ip.payment_mode, ip.reference_no, ip.remarks, ip.deposit_account_id,
            i.invoice_no, c.customer_name, a.account_name AS deposit_account_name
        FROM invoice_payments ip
        LEFT JOIN invoices i ON i.id = ip.invoice_id
        LEFT JOIN customers c ON c.id = i.customer_id
        LEFT JOIN accounts a ON a.id = ip.deposit_account_id
        WHERE i.invoice_no LIKE ? OR c.customer_name LIKE ? OR ip.reference_no LIKE ?
        ORDER BY ip.payment_date DESC, ip.id DESC LIMIT 300", 'sss', [$q, $q, $q])]);
}

if ($route === 'payments' && $method === 'POST') {
    $b = body();
    $invId = (int)($b['invoice_id'] ?? 0);
    $amt = round((float)($b['amount'] ?? 0), 2);
    $date = sx_ymd(s($b['payment_date'] ?? ''));
    $mode = s($b['payment_mode'] ?? 'NEFT / RTGS');
    if (!in_array($mode, ['Cash', 'NEFT / RTGS', 'UPI', 'Cheque', 'Card'], true)) $mode = 'NEFT / RTGS';
    $ref = s($b['reference_no'] ?? ''); $rem = s($b['remarks'] ?? '');
    [$depList, $defDep] = sx_deposit_accounts($conn);
    $dep = (int)($b['deposit_account_id'] ?? 0);
    if ($dep <= 0 || !in_array($dep, array_map('intval', array_column($depList, 'id')), true)) $dep = $defDep;
    if ($invId <= 0 || $amt <= 0) fail('Please enter a valid receipt amount and date.');

    $conn->begin_transaction();
    try {
        $inv = one($conn, "SELECT id, invoice_no, grand_total FROM invoices WHERE id = ? FOR UPDATE", 'i', [$invId]);
        if (!$inv) throw new Exception('Invoice not found.');
        $balance = round((float)$inv['grand_total'] - sx_paid_total($conn, $invId), 2);
        if ($balance <= 0.00) throw new Exception("Invoice {$inv['invoice_no']} is already received in full.");
        if ($amt > $balance + 0.01) throw new Exception('Receipt (Rs ' . number_format($amt, 2) . ') exceeds remaining pending balance (Rs ' . number_format($balance, 2) . ').');

        if (sx_has_col($conn, 'invoice_payments', 'deposit_account_id') && $dep > 0) {
            $st = $conn->prepare("INSERT INTO invoice_payments (invoice_id, payment_date, amount, payment_mode, reference_no, remarks, deposit_account_id) VALUES (?,?,?,?,?,?,?)");
            $st->bind_param('isdsssi', $invId, $date, $amt, $mode, $ref, $rem, $dep);
        } else {
            $st = $conn->prepare("INSERT INTO invoice_payments (invoice_id, payment_date, amount, payment_mode, reference_no, remarks) VALUES (?,?,?,?,?,?)");
            $st->bind_param('isdsss', $invId, $date, $amt, $mode, $ref, $rem);
        }
        sx_exec($st, 'Could not save receipt'); $payId = (int)$conn->insert_id; $st->close();
        $st = $conn->prepare("INSERT INTO collection_receipt_invoices (payment_id, invoice_id, allocated_amount) VALUES (?,?,?)");
        $st->bind_param('iid', $payId, $invId, $amt); sx_exec($st, 'Could not map receipt'); $st->close();

        $arRow = one($conn, "SELECT id FROM accounts WHERE TRIM(account_code) = '1-1004' LIMIT 1");
        if ($dep > 0) sx_bal($conn, $dep, $amt);
        if ($arRow) sx_bal($conn, (int)$arRow['id'], -$amt);
        $conn->commit();
        out(['ok' => true, 'message' => 'Recorded receipt of Rs ' . number_format($amt, 2) . ' against Invoice ' . $inv['invoice_no'] . '.', 'id' => $payId]);
    } catch (Throwable $e) {
        $conn->rollback();
        fail($e->getMessage());
    }
}

if ($route === 'payments' && $method === 'DELETE') {
    if ($id <= 0) fail('Missing id.');
    [$depList, $defDep] = sx_deposit_accounts($conn);
    $conn->begin_transaction();
    try {
        $hasDep = sx_has_col($conn, 'invoice_payments', 'deposit_account_id');
        $rec = one($conn, $hasDep ? "SELECT amount, deposit_account_id FROM invoice_payments WHERE id = ? FOR UPDATE" : "SELECT amount FROM invoice_payments WHERE id = ? FOR UPDATE", 'i', [$id]);
        $st = $conn->prepare("DELETE FROM collection_receipt_invoices WHERE payment_id = ?");
        $st->bind_param('i', $id); sx_exec($st, 'Delete mapping failed'); $st->close();
        $st = $conn->prepare("DELETE FROM invoice_payments WHERE id = ?");
        $st->bind_param('i', $id); sx_exec($st, 'Delete receipt failed'); $aff = $st->affected_rows; $st->close();
        if ($aff > 0 && $rec) {
            $amt = round((float)$rec['amount'], 2);
            $dep = (int)($rec['deposit_account_id'] ?? 0);
            if ($dep <= 0) $dep = $defDep;
            if ($amt > 0) {
                $arRow = one($conn, "SELECT id FROM accounts WHERE TRIM(account_code) = '1-1004' LIMIT 1");
                if ($dep > 0) sx_bal($conn, $dep, -$amt);
                if ($arRow) sx_bal($conn, (int)$arRow['id'], $amt);
            }
        }
        $conn->commit();
        if ($aff > 0) out(['ok' => true, 'message' => 'Receipt deleted, deposit account & Accounts Receivable (1-1004) adjusted.']);
        fail('Receipt was not found.', 404);
    } catch (Throwable $e) {
        $conn->rollback();
        fail('Failed to delete receipt: ' . $e->getMessage(), 500);
    }
}
