// TableScope Mock Backend
// Implements the full API contract from docs/api-contract.md
// Run with: node server.js [--delay <seconds>] [--stopped <db_id>]
// Serves on http://localhost:3001

const http = require("http");

const PORT = 3001;
const API_VERSION = "1";

// How long the activity takes, to try the app with a slow server
const delayAt = process.argv.indexOf("--delay");
const DELAY_SECONDS = delayAt === -1 ? 0 : Number(process.argv[delayAt + 1]);
if (!(DELAY_SECONDS >= 0)) {
  console.error("--delay needs a number of seconds, for example --delay 5");
  process.exit(1);
}

// ---------------------------------------------------------------------------
// Fixture data
// ---------------------------------------------------------------------------

const DATABASES = [
  { db_id: "sports2020", label: "Sports 2020",           host: "192.168.1.10", platform: "OpenEdge", type: "PROGRESS", index_activity: true },
  { db_id: "inventory",  label: "Inventory (Production)", host: "db-prod-01",   platform: "OpenEdge", type: "PROGRESS", index_activity: true },
];

const SESSIONS = {
  sports2020: [
    { session_id: 1, username: "admin",   pid: 10011, client_type: "LOCAL",  started_at: "2024-03-01T08:00:00.412Z" },
    { session_id: 2, username: "appuser", pid: 10012, client_type: "REMOTE", client_address: "192.168.1.21", started_at: "2024-03-01T09:15:00.087Z" },
    { session_id: 3, username: "devuser", pid: 10013, client_type: "REMOTE", client_address: "192.168.1.22", started_at: "2024-03-01T11:30:00.655Z" },
  ],
  inventory: [
    { session_id: 4, username: "admin",   pid: 20001, client_type: "LOCAL",  started_at: "2024-03-01T07:00:00.230Z" },
    { session_id: 5, username: "svcacct", pid: 20002, client_type: "REMOTE", client_address: "192.168.1.30", started_at: "2024-03-01T07:01:00.918Z" },
  ],
};

// Base cumulative counters — the mock increments these on each request to
// simulate live database activity.
const BASE_TABLES = {
  sports2020: [
    { table_name: "customer",    reads: 12450, creates:  320, updates:  89, deletes:  12 },
    { table_name: "order",       reads:  8921, creates: 1204, updates: 340, deletes:  88 },
    { table_name: "orderline",   reads:  7640, creates: 3611, updates: 120, deletes: 100 },
    { table_name: "product",     reads:  5500, creates:   10, updates:  55, deletes:   2 },
    { table_name: "salesperson", reads:   980, creates:    2, updates:  14, deletes:   0 },
    { table_name: "invoice",     reads:  3200, creates:  800, updates: 200, deletes:   5 },
    { table_name: "payment",     reads:  2100, creates:  750, updates:  10, deletes:   0 },
    { table_name: "region",      reads:   400, creates:    0, updates:   2, deletes:   0 },
    { table_name: "warehouse",   reads:   310, creates:    0, updates:   8, deletes:   0 },
    { table_name: "audit_log",   reads:     0, creates: 4800, updates:   0, deletes:   0 },
    // Outside the range that the database counts
    { table_name: "archive",     reads:     0, creates:    0, updates:   0, deletes:   0, counted: false },
  ],
  inventory: [
    // Core item & stock
    { table_name: "item",                   reads: 22000, creates:  500, updates: 1200, deletes:   30 },
    { table_name: "item_description",       reads:  8100, creates:  490, updates:  310, deletes:   28 },
    { table_name: "item_category",          reads:  4200, creates:    8, updates:   22, deletes:    1 },
    { table_name: "item_subcategory",       reads:  3800, creates:   12, updates:   18, deletes:    0 },
    { table_name: "item_attribute",         reads:  6100, creates:  120, updates:   80, deletes:    5 },
    { table_name: "item_attribute_value",   reads:  5900, creates:  118, updates:   75, deletes:    4 },
    { table_name: "item_unit",              reads:  2900, creates:    2, updates:    6, deletes:    0 },
    { table_name: "item_conversion",        reads:  1800, creates:    4, updates:   10, deletes:    0 },
    { table_name: "item_barcode",           reads:  3300, creates:   60, updates:   14, deletes:    2 },
    { table_name: "item_image",             reads:  2100, creates:   45, updates:   20, deletes:    3 },
    // Stock & location
    { table_name: "stock_level",            reads: 18500, creates:    0, updates: 4200, deletes:    0 },
    { table_name: "stock_reservation",      reads:  7200, creates: 1800, updates:  900, deletes: 1750 },
    { table_name: "stock_adjustment",       reads:  2400, creates:  340, updates:    0, deletes:    0 },
    { table_name: "stock_count",            reads:  1100, creates:   80, updates:   60, deletes:    0 },
    { table_name: "stock_count_line",       reads:  3200, creates:  900, updates:  700, deletes:    0 },
    { table_name: "location",               reads:  8800, creates:   20, updates:  300, deletes:    5 },
    { table_name: "location_zone",          reads:  3100, creates:    4, updates:   12, deletes:    0 },
    { table_name: "location_aisle",         reads:  2800, creates:    6, updates:    8, deletes:    0 },
    { table_name: "bin",                    reads:  6600, creates:   30, updates:   88, deletes:    2 },
    { table_name: "bin_content",            reads: 14000, creates: 2100, updates: 1800, deletes: 2000 },
    // Movement & transfer
    { table_name: "movement",               reads:  5400, creates: 2200, updates:    0, deletes:    0 },
    { table_name: "movement_line",          reads:  8900, creates: 5500, updates:    0, deletes:    0 },
    { table_name: "transfer_order",         reads:  3600, creates:  420, updates:  380, deletes:    8 },
    { table_name: "transfer_order_line",    reads:  7100, creates: 1260, updates:  900, deletes:   20 },
    { table_name: "transfer_receipt",       reads:  2800, creates:  400, updates:  200, deletes:    0 },
    { table_name: "transfer_receipt_line",  reads:  5600, creates: 1200, updates:  400, deletes:    0 },
    { table_name: "pick_list",              reads:  4400, creates:  800, updates:  780, deletes:    0 },
    { table_name: "pick_list_line",         reads:  9200, creates: 2400, updates: 2200, deletes:    0 },
    { table_name: "pack_list",              reads:  3800, creates:  700, updates:  680, deletes:    0 },
    { table_name: "pack_list_line",         reads:  7600, creates: 2100, updates: 1900, deletes:    0 },
    // Supplier & purchasing
    { table_name: "supplier",               reads:  1200, creates:    5, updates:   40, deletes:    1 },
    { table_name: "supplier_contact",       reads:   800, creates:    8, updates:   22, deletes:    2 },
    { table_name: "supplier_item",          reads:  4100, creates:   60, updates:  120, deletes:    4 },
    { table_name: "supplier_price",         reads:  3600, creates:   55, updates:  200, deletes:   10 },
    { table_name: "supplier_lead_time",     reads:  1900, creates:   10, updates:   45, deletes:    0 },
    { table_name: "purchase",               reads:  3300, creates:  600, updates:  150, deletes:    8 },
    { table_name: "purchase_line",          reads:  6800, creates: 1800, updates:  400, deletes:   20 },
    { table_name: "purchase_receipt",       reads:  2600, creates:  580, updates:  100, deletes:    0 },
    { table_name: "purchase_receipt_line",  reads:  5200, creates: 1740, updates:  200, deletes:    0 },
    { table_name: "purchase_return",        reads:   600, creates:   40, updates:   30, deletes:    0 },
    // Customer & sales orders
    { table_name: "customer",               reads:  9400, creates:  120, updates:  340, deletes:    6 },
    { table_name: "customer_address",       reads:  4200, creates:  115, updates:  280, deletes:    5 },
    { table_name: "customer_contact",       reads:  2800, creates:   90, updates:  140, deletes:    3 },
    { table_name: "sales_order",            reads: 11200, creates: 1400, updates:  800, deletes:   22 },
    { table_name: "sales_order_line",       reads: 22400, creates: 4200, updates: 1600, deletes:   66 },
    { table_name: "sales_order_hold",       reads:   900, creates:   80, updates:   70, deletes:   75 },
    { table_name: "backorder",              reads:  3100, creates:  600, updates:  500, deletes:  490 },
    { table_name: "backorder_line",         reads:  6200, creates: 1800, updates: 1500, deletes: 1470 },
    { table_name: "shipment",               reads:  4800, creates:  900, updates:  860, deletes:    0 },
    { table_name: "shipment_line",          reads:  9600, creates: 2700, updates: 2580, deletes:    0 },
    // Pricing & promotions
    { table_name: "price_list",             reads:  5500, creates:   15, updates:   80, deletes:    2 },
    { table_name: "price_list_line",        reads: 12000, creates:  200, updates:  600, deletes:   18 },
    { table_name: "discount_scheme",        reads:  2200, creates:   10, updates:   30, deletes:    1 },
    { table_name: "discount_rule",          reads:  4400, creates:   20, updates:   60, deletes:    2 },
    { table_name: "promotion",              reads:  1800, creates:   12, updates:   24, deletes:    3 },
    { table_name: "promotion_item",         reads:  3600, creates:   36, updates:   48, deletes:    6 },
    { table_name: "tax_code",               reads:  6800, creates:    2, updates:    8, deletes:    0 },
    { table_name: "tax_rate",               reads:  6700, creates:    4, updates:   12, deletes:    0 },
    { table_name: "currency",               reads:  3200, creates:    1, updates:    4, deletes:    0 },
    { table_name: "exchange_rate",          reads:  4100, creates:   10, updates:   28, deletes:    0 },
    // Warehouse ops
    { table_name: "warehouse",              reads:   900, creates:    1, updates:    6, deletes:    0 },
    { table_name: "warehouse_zone",         reads:  1400, creates:    2, updates:    8, deletes:    0 },
    { table_name: "dock",                   reads:   600, creates:    0, updates:    4, deletes:    0 },
    { table_name: "dock_appointment",       reads:  1200, creates:  120, updates:  110, deletes:    5 },
    { table_name: "replenishment_rule",     reads:  2800, creates:   18, updates:   40, deletes:    2 },
    { table_name: "replenishment_order",    reads:  1600, creates:  200, updates:  190, deletes:    0 },
    { table_name: "replenishment_line",     reads:  3200, creates:  600, updates:  570, deletes:    0 },
    { table_name: "cycle_count_schedule",   reads:   800, creates:   24, updates:   20, deletes:    0 },
    { table_name: "cycle_count_result",     reads:  1600, creates:   96, updates:    0, deletes:    0 },
    { table_name: "quarantine",             reads:   400, creates:   15, updates:   12, deletes:   10 },
    // Finance & costing
    { table_name: "cost_centre",            reads:  2100, creates:    2, updates:    6, deletes:    0 },
    { table_name: "gl_account",             reads:  3800, creates:    4, updates:   10, deletes:    0 },
    { table_name: "journal_entry",          reads:  2600, creates:  480, updates:    0, deletes:    0 },
    { table_name: "journal_line",           reads:  5200, creates: 1440, updates:    0, deletes:    0 },
    { table_name: "invoice",                reads:  4400, creates:  900, updates:  200, deletes:    4 },
    { table_name: "invoice_line",           reads:  8800, creates: 2700, updates:  400, deletes:    8 },
    { table_name: "payment",                reads:  2200, creates:  860, updates:   80, deletes:    0 },
    { table_name: "payment_allocation",     reads:  4400, creates: 1720, updates:  160, deletes:    0 },
    { table_name: "credit_note",            reads:   800, creates:   60, updates:   20, deletes:    0 },
    { table_name: "credit_note_line",       reads:  1600, creates:  180, updates:   40, deletes:    0 },
    // Config & reference
    { table_name: "company",                reads:  1100, creates:    0, updates:    2, deletes:    0 },
    { table_name: "branch",                 reads:  2200, creates:    1, updates:    4, deletes:    0 },
    { table_name: "department",             reads:  1800, creates:    2, updates:    6, deletes:    0 },
    { table_name: "employee",               reads:  3400, creates:   10, updates:   28, deletes:    1 },
    { table_name: "user_account",           reads:  4800, creates:    8, updates:   40, deletes:    1 },
    { table_name: "role",                   reads:  2400, creates:    2, updates:    8, deletes:    0 },
    { table_name: "permission",             reads:  6200, creates:    4, updates:   12, deletes:    0 },
    { table_name: "country",                reads:  1600, creates:    0, updates:    1, deletes:    0 },
    { table_name: "region",                 reads:  1400, creates:    1, updates:    2, deletes:    0 },
    { table_name: "carrier",                reads:  2600, creates:    4, updates:   14, deletes:    0 },
    // Audit & logging
    { table_name: "audit_log",              reads:     0, creates: 8200, updates:    0, deletes:    0 },
    { table_name: "event_log",              reads:   200, creates: 6400, updates:    0, deletes:    0 },
    { table_name: "error_log",              reads:   800, creates:   44, updates:    0, deletes:    0 },
    { table_name: "session_log",            reads:   400, creates:  180, updates:  175, deletes:    0 },
    { table_name: "change_log",             reads:   300, creates: 3600, updates:    0, deletes:    0 },
    { table_name: "notification",           reads:  1200, creates:  440, updates:  420, deletes:  400 },
    { table_name: "notification_template",  reads:  1100, creates:    2, updates:    6, deletes:    0 },
    { table_name: "scheduled_job",          reads:   600, creates:    4, updates:   48, deletes:    0 },
    { table_name: "job_run",                reads:   800, creates:   48, updates:   46, deletes:    0 },
    { table_name: "job_run_log",            reads:   200, creates:  240, updates:    0, deletes:    0 },
  ],
};

// Indexes of some tables. Every other table gets a primary index and one on the name
const INDEXES = {
  customer: [
    { index_name: "CustNum", primary: true, unique: true, fields: ["CustNum"] },
    { index_name: "Name", fields: ["Name"] },
    { index_name: "CountryPost", fields: ["Country", "PostalCode"] },
    // Outside the range that the database counts
    { index_name: "Comments", fields: ["Comments"], counted: false },
  ],
  order: [
    { index_name: "OrderNum", primary: true, unique: true, fields: ["OrderNum"] },
    { index_name: "CustOrder", unique: true, fields: ["CustNum", "OrderNum"] },
    { index_name: "OrderDate", fields: ["OrderDate"] },
  ],
};

function indexesOf({ table_name, counted }) {
  const indexes = INDEXES[table_name] ?? [
    { index_name: "id", primary: true, unique: true, fields: [`${table_name}_id`] },
    { index_name: "name", fields: ["name"] },
  ];
  // The indexes of a table that is not counted are not counted either
  return counted === false ? indexes.map((index) => ({ ...index, counted })) : indexes;
}

// A database that the server knows but cannot read
const stoppedAt = process.argv.indexOf("--stopped");
const STOPPED_ID = stoppedAt === -1 ? null : process.argv[stoppedAt + 1];
if (STOPPED_ID !== null && !DATABASES.some((database) => database.db_id === STOPPED_ID)) {
  console.error(`--stopped needs one of ${DATABASES.map((database) => database.db_id).join(", ")}`);
  process.exit(1);
}

// Counters grow each request to simulate live activity
const counters = JSON.parse(JSON.stringify(BASE_TABLES));
const COUNTING_SINCE = new Date().toISOString();

// Reads of each index since COUNTING_SINCE. The first tick starts them at the reads of the base counters
const indexReads = {};

function indexKey(dbId, tableName, indexName) {
  return `${dbId}/${tableName}/${indexName}`;
}

for (const [dbId, tables] of Object.entries(counters)) {
  for (const table of tables) {
    for (const index of indexesOf(table)) {
      const share = index.primary ? 0.8 : 0.1;
      indexReads[indexKey(dbId, table.table_name, index.index_name)] = index.counted === false ? 0 : Math.floor(table.reads * share);
    }
  }
}

function tickCounters(dbId) {
  for (const table of counters[dbId]) {
    if (table.counted === false) continue;
    table.reads   += Math.floor(Math.random() * 80);
    table.creates += Math.floor(Math.random() * 15);
    table.updates += Math.floor(Math.random() * 10);
    table.deletes += Math.floor(Math.random() * 3);
    for (const index of indexesOf(table)) {
      if (index.counted === false) continue;
      indexReads[indexKey(dbId, table.table_name, index.index_name)] += Math.floor(Math.random() * (index.primary ? 80 : 10));
    }
  }
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

function nowIso() {
  return new Date().toISOString().replace(/\.\d{3}Z$/, "Z");
}

function send(res, status, body) {
  const json = JSON.stringify(body, null, 2);
  res.writeHead(status, {
    "Content-Type": "application/json",
    "Access-Control-Allow-Origin": "*",
    "Access-Control-Allow-Methods": "GET, OPTIONS",
  });
  res.end(json);
}

function notFound(res, message) {
  send(res, 404, { error: message });
}

function methodNotAllowed(res) {
  send(res, 405, { error: "Method not allowed" });
}

// ---------------------------------------------------------------------------
// Route handlers
// ---------------------------------------------------------------------------

function handleHealth(res) {
  send(res, 200, { status: "ok", version: API_VERSION, timestamp: nowIso() });
}

function handleDatabases(res) {
  send(res, 200, {
    databases: DATABASES.filter((database) => database.db_id !== STOPPED_ID),
    unavailable_db_ids: STOPPED_ID === null ? undefined : [STOPPED_ID],
  });
}

function handleStats(res, dbId, sessionId, withIndexes) {
  if (!Object.hasOwn(counters, dbId) || dbId === STOPPED_ID) return notFound(res, "Database not found");

  if (sessionId !== null && !/^0*[1-9]\d*$/.test(sessionId)) return send(res, 400, { error: "Invalid session_id" });

  tickCounters(dbId);

  let tables = counters[dbId];
  if (withIndexes) {
    tables = tables.map((table) => ({
      ...table,
      indexes: indexesOf(table).map(({ index_name, counted }) => ({
        index_name,
        reads: indexReads[indexKey(dbId, table.table_name, index_name)],
        counted,
      })),
    }));
  }
  let sessionStartedAt;

  if (sessionId !== null) {
    const sid = parseInt(sessionId, 10);
    const sessions = SESSIONS[dbId] ?? [];
    const session = sessions.find((s) => s.session_id === sid);
    if (!session) {
      // Session not found — return empty tables (session may have ended)
      return send(res, 200, { timestamp: nowIso(), counting_since: COUNTING_SINCE, tables: [] });
    }
    sessionStartedAt = session.started_at;
    // Like a real server, return every table. This session has used only half of them, and less than all sessions together
    tables = tables.map((table, i) => {
      const share = i % 2 === sid % 2 ? 0.3 : 0;
      return {
        ...table,
        reads:   Math.floor(table.reads   * share),
        creates: Math.floor(table.creates * share),
        updates: Math.floor(table.updates * share),
        deletes: Math.floor(table.deletes * share),
        indexes: table.indexes?.map((index) => ({ ...index, reads: Math.floor(index.reads * share) })),
      };
    });
  }

  // JSON leaves out what is undefined
  send(res, 200, { timestamp: nowIso(), counting_since: COUNTING_SINCE, session_started_at: sessionStartedAt, tables });
}

function handleSessions(res, dbId) {
  if (!Object.hasOwn(SESSIONS, dbId) || dbId === STOPPED_ID) return notFound(res, "Database not found");
  send(res, 200, { sessions: SESSIONS[dbId] });
}

function handleIndexes(res, dbId) {
  if (!Object.hasOwn(counters, dbId) || dbId === STOPPED_ID) return notFound(res, "Database not found");
  send(res, 200, {
    tables: counters[dbId].map((table) => ({
      table_name: table.table_name,
      indexes: indexesOf(table).map(({ counted, ...index }) => index),
    })),
  });
}

// ---------------------------------------------------------------------------
// Router
// ---------------------------------------------------------------------------

const router = [
  { pattern: /^\/api\/health$/,                       handler: (res) => handleHealth(res) },
  { pattern: /^\/api\/databases$/,                    handler: (res) => handleDatabases(res) },
  { pattern: /^\/api\/databases\/([^/]+)\/sessions$/, handler: (res, dbId) => handleSessions(res, dbId) },
  { pattern: /^\/api\/databases\/([^/]+)\/stats$/,    handler: (res, dbId, query) => setTimeout(() => handleStats(res, dbId, query.get("session_id"), query.get("indexes") === "true"), DELAY_SECONDS * 1000) },
  { pattern: /^\/api\/databases\/([^/]+)\/indexes$/,  handler: (res, dbId) => handleIndexes(res, dbId) },
];

// ---------------------------------------------------------------------------
// Server
// ---------------------------------------------------------------------------

const server = http.createServer((req, res) => {
  const url = new URL(req.url, `http://localhost:${PORT}`);

  // Browsers may ask first whether the app may use this address
  if (req.method === "OPTIONS") {
    res.writeHead(204, {
      "Access-Control-Allow-Origin": "*",
      "Access-Control-Allow-Methods": "GET, OPTIONS",
    });
    return res.end();
  }

  if (req.method !== "GET") return methodNotAllowed(res);

  for (const route of router) {
    const match = url.pathname.match(route.pattern);
    if (match) return route.handler(res, match[1], url.searchParams);
  }

  notFound(res, "Not found");
});

// Only for programs on this computer
server.listen(PORT, "localhost", () => {
  console.log(`TableScope mock backend running at http://localhost:${PORT}`);
  console.log(`  GET /api/health`);
  console.log(`  GET /api/databases`);
  console.log(`  GET /api/databases/{db_id}/stats`);
  console.log(`  GET /api/databases/{db_id}/stats?session_id={n}`);
  console.log(`  GET /api/databases/{db_id}/sessions`);
  console.log(`  GET /api/databases/{db_id}/indexes`);
  if (DELAY_SECONDS > 0) console.log(`The activity takes ${DELAY_SECONDS} seconds`);
  if (STOPPED_ID !== null) console.log(`${STOPPED_ID} cannot be read`);
});
