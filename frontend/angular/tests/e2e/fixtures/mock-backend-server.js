const http = require('node:http');
const { URL } = require('node:url');

const port = Number(process.env.PORT);

const state = {
  statsRequestCount: 0,
  offlineRemaining: 0,
  databaseStopped: false,
  countingSince: '2026-03-08T06:00:00.250Z',
  mode: 'default'
};

const defaultDatabases = [
  {
    db_id: 'sports2000',
    label: 'Sports 2000',
    host: 'localhost',
    platform: 'OpenEdge',
    type: 'PROGRESS',
    index_activity: true
  }
];

// The reads of each index are its share of the reads of its table, so they grow together
const defaultIndexes = {
  customer: [
    { index_name: 'CustNum', primary: true, unique: true, fields: ['CustNum'], share: 0.5 },
    { index_name: 'Name', fields: ['Name'], share: 1 },
    { index_name: 'Comments', fields: ['Comments'], share: 0, counted: false }
  ],
  order: [
    { index_name: 'OrderNum', primary: true, unique: true, fields: ['OrderNum'], share: 1 },
    { index_name: 'CustOrder', unique: true, fields: ['CustNum', 'OrderNum'], share: 0 }
  ],
  invoice: [
    { index_name: 'InvoiceNum', primary: true, unique: true, fields: ['InvoiceNum'], share: 1 }
  ]
};

function listIndexes() {
  return Object.entries(defaultIndexes).map(([tableName, indexes]) => ({
    table_name: tableName,
    indexes: indexes.map(({ share, counted, ...index }) => index)
  }));
}

function addIndexReads(tables) {
  return tables.map((table) => ({
    ...table,
    indexes: (defaultIndexes[table.table_name] ?? []).map(({ index_name, share, counted }) => ({
      index_name,
      reads: Math.floor(table.reads * share),
      ...(counted === false && { counted })
    }))
  }));
}

const defaultSessions = [
  {
    session_id: 101,
    username: 'sports-app'
  },
  {
    session_id: 202,
    username: 'batch-user',
    client_address: '192.168.1.20'
  }
];

const cumulativeSequence = [
  [
    { table_name: 'customer', reads: 100, creates: 3, updates: 6, deletes: 0 },
    { table_name: 'order', reads: 80, creates: 2, updates: 4, deletes: 1 },
    { table_name: 'invoice', reads: 10, creates: 1, updates: 1, deletes: 0 }
  ],
  [
    { table_name: 'customer', reads: 120, creates: 5, updates: 9, deletes: 0 },
    { table_name: 'order', reads: 95, creates: 3, updates: 5, deletes: 1 },
    { table_name: 'invoice', reads: 10, creates: 1, updates: 1, deletes: 0 }
  ],
  [
    { table_name: 'customer', reads: 140, creates: 5, updates: 12, deletes: 0 },
    { table_name: 'order', reads: 96, creates: 4, updates: 6, deletes: 1 },
    { table_name: 'invoice', reads: 10, creates: 1, updates: 1, deletes: 0 }
  ],
  [
    { table_name: 'customer', reads: 160, creates: 6, updates: 14, deletes: 0 },
    { table_name: 'order', reads: 110, creates: 5, updates: 7, deletes: 2 },
    { table_name: 'invoice', reads: 10, creates: 1, updates: 1, deletes: 0 }
  ]
];

const sessionSnapshots = {
  all: [
    { table_name: 'customer', reads: 100, creates: 3, updates: 6, deletes: 0 },
    { table_name: 'order', reads: 80, creates: 2, updates: 4, deletes: 1 },
    { table_name: 'invoice', reads: 10, creates: 1, updates: 1, deletes: 0 }
  ],
  '101': [
    { table_name: 'customer', reads: 70, creates: 2, updates: 5, deletes: 0 },
    { table_name: 'order', reads: 20, creates: 1, updates: 1, deletes: 0 },
    { table_name: 'invoice', reads: 0, creates: 0, updates: 0, deletes: 0 }
  ],
  '202': [
    { table_name: 'customer', reads: 30, creates: 1, updates: 1, deletes: 0 },
    { table_name: 'order', reads: 60, creates: 1, updates: 3, deletes: 1 },
    { table_name: 'invoice', reads: 10, creates: 1, updates: 1, deletes: 0 }
  ]
};

function writeJson(response, statusCode, payload) {
  response.writeHead(statusCode, {
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Methods': 'GET,POST,OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type',
    'Content-Type': 'application/json'
  });
  response.end(JSON.stringify(payload));
}

function readBody(request) {
  return new Promise((resolve, reject) => {
    let body = '';
    request.setEncoding('utf8');
    request.on('data', (chunk) => {
      body += chunk;
    });
    request.on('end', () => {
      resolve(body);
    });
    request.on('error', reject);
  });
}

function getTimestamp(offsetSeconds = 0) {
  return new Date(Date.UTC(2026, 2, 8, 7, 0, offsetSeconds)).toISOString();
}

function getStatsSnapshot(sessionId) {
  if (sessionId !== null) {
    return sessionSnapshots[sessionId] ?? [];
  }

  const snapshot = cumulativeSequence[Math.min(state.statsRequestCount, cumulativeSequence.length - 1)];
  state.statsRequestCount += 1;
  return snapshot;
}

function handleControl(response, payload) {
  if (payload.action === 'reset') {
    state.statsRequestCount = 0;
    state.offlineRemaining = 0;
    state.databaseStopped = false;
    state.countingSince = '2026-03-08T06:00:00.250Z';
    state.mode = 'default';
    writeJson(response, 200, { ok: true, state });
    return;
  }

  // The counters start at zero again, and then count some activity
  if (payload.action === 'restart-database') {
    state.statsRequestCount = 0;
    state.countingSince = '2026-03-08T07:00:00.417Z';
    writeJson(response, 200, { ok: true, state });
    return;
  }

  // The server still knows it, but cannot read it
  if (payload.action === 'stop-database' || payload.action === 'start-database') {
    state.databaseStopped = payload.action === 'stop-database';
    writeJson(response, 200, { ok: true, state });
    return;
  }

  if (payload.action === 'offline-once') {
    state.offlineRemaining = typeof payload.count === 'number' ? payload.count : 1;
    writeJson(response, 200, { ok: true, state });
    return;
  }

  writeJson(response, 400, { error: 'Unsupported control action.' });
}

const server = http.createServer(async (request, response) => {
  if (request.method === 'OPTIONS') {
    response.writeHead(204, {
      'Access-Control-Allow-Origin': '*',
      'Access-Control-Allow-Methods': 'GET,POST,OPTIONS',
      'Access-Control-Allow-Headers': 'Content-Type'
    });
    response.end();
    return;
  }

  if (request.url === undefined) {
    writeJson(response, 400, { error: 'Missing request URL.' });
    return;
  }

  const url = new URL(request.url, `http://127.0.0.1:${String(port)}`);

  if (request.method === 'POST' && url.pathname === '/__control') {
    const body = await readBody(request);
    let payload = {};
    try {
      payload = JSON.parse(body);
    } catch {
      writeJson(response, 400, { error: 'Invalid JSON.' });
      return;
    }

    handleControl(response, payload);
    return;
  }

  if (request.method !== 'GET') {
    writeJson(response, 405, { error: 'Method not allowed.' });
    return;
  }

  if (url.pathname === '/api/health') {
    writeJson(response, 200, {
      status: 'ok',
      version: '1',
      timestamp: getTimestamp(state.statsRequestCount)
    });
    return;
  }

  if (url.pathname === '/api/databases') {
    writeJson(
      response,
      200,
      state.databaseStopped
        ? { databases: [], unavailable_db_ids: defaultDatabases.map((database) => database.db_id) }
        : { databases: defaultDatabases }
    );
    return;
  }

  if (state.databaseStopped && url.pathname.startsWith('/api/databases/')) {
    writeJson(response, 404, { error: 'Database not found' });
    return;
  }

  if (url.pathname === '/api/databases/sports2000/sessions') {
    writeJson(response, 200, { sessions: defaultSessions });
    return;
  }

  if (url.pathname === '/api/databases/sports2000/indexes') {
    writeJson(response, 200, { tables: listIndexes() });
    return;
  }

  if (url.pathname === '/api/databases/sports2000/stats') {
    if (state.offlineRemaining > 0) {
      state.offlineRemaining -= 1;
      writeJson(response, 503, { error: 'Mock backend offline.' });
      return;
    }

    const sessionId = url.searchParams.get('session_id');
    if (sessionId !== null && !/^0*[1-9]\d*$/.test(sessionId)) {
      writeJson(response, 400, { error: 'Invalid session_id' });
      return;
    }

    const tables = getStatsSnapshot(sessionId);
    writeJson(response, 200, {
      timestamp: getTimestamp(state.statsRequestCount),
      counting_since: state.countingSince,
      tables: url.searchParams.get('indexes') === 'true' ? addIndexReads(tables) : tables
    });
    return;
  }

  writeJson(response, 404, { error: 'Not found.' });
});

server.listen(port, '127.0.0.1', () => {
  process.stdout.write(`Mock backend listening on http://127.0.0.1:${String(port)}\n`);
});
