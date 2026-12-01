/**
 * Development Mock Gateway for XEV 9S Companion Platform (UC-06 Trips).
 *
 * Serves rich trip fixtures (25 completed trips across multiple days, 1 ongoing trip,
 * 1 trip with an empty route, 1 trip with null energy & null end location) with
 * pagination, status filtering, and UTC date-range filtering on port 4012.
 *
 * All other requests are transparently forwarded to Prism (localhost:4010) with CORS enabled.
 *
 * Usage:
 *   node scripts/mock-gateway.js
 *   flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:4012
 */

const http = require('http');
const url = require('url');

const GATEWAY_PORT = Number(process.env.PORT || 4012);
const PRISM_HOST = process.env.PRISM_HOST || '127.0.0.1';
const PRISM_PORT = Number(process.env.PRISM_PORT || 4010);

const SAMPLE_ROUTE = [
  { latitude: 12.9716, longitude: 77.5946, timestamp: '2026-11-24T09:00:00.000Z', speed_kmh: 18.0 },
  { latitude: 12.9724, longitude: 77.5958, timestamp: '2026-11-24T09:05:00.000Z', speed_kmh: 34.5 },
  { latitude: 12.9735, longitude: 77.5975, timestamp: '2026-11-24T09:12:00.000Z', speed_kmh: 46.2 },
  { latitude: 12.9748, longitude: 77.5992, timestamp: '2026-11-24T09:20:00.000Z', speed_kmh: 38.0 },
  { latitude: 12.9759, longitude: 77.6010, timestamp: '2026-11-24T09:28:00.000Z', speed_kmh: 24.4 },
  { latitude: 12.9772, longitude: 77.6032, timestamp: '2026-11-24T09:34:00.000Z', speed_kmh: 0.0 },
];

function buildFixtures() {
  const now = new Date();
  const trips = [];

  // 1. Ongoing trip (newest)
  const ongoingStart = new Date(now.getTime() - 14 * 60 * 1000);
  trips.push({
    trip_id: 'trp_ongoing_01',
    status: 'ongoing',
    started_at: ongoingStart.toISOString(),
    ended_at: null,
    start_location: {
      latitude: 12.9716,
      longitude: 77.5946,
      description: 'MG Road, Bengaluru',
    },
    end_location: null,
    distance_km: 4.2,
    duration_seconds: null,
    energy_consumed_kwh: null,
    average_speed_kmh: null,
    battery: { start_percent: 82.0, end_percent: null },
    route: SAMPLE_ROUTE.slice(0, 4).map((p, idx) => ({
      ...p,
      timestamp: new Date(ongoingStart.getTime() + idx * 180000).toISOString(),
    })),
  });

  // 2. Completed trip with empty route (today)
  const emptyRouteStart = new Date(now.getTime() - 3 * 60 * 60 * 1000);
  const emptyRouteEnd = new Date(emptyRouteStart.getTime() + 18 * 60 * 1000);
  trips.push({
    trip_id: 'trp_empty_route',
    status: 'completed',
    started_at: emptyRouteStart.toISOString(),
    ended_at: emptyRouteEnd.toISOString(),
    start_location: {
      latitude: 12.9352,
      longitude: 77.6245,
      description: 'Koramangala 4th Block, Bengaluru',
    },
    end_location: {
      latitude: 12.9784,
      longitude: 77.6408,
      description: 'Indiranagar 100ft Road, Bengaluru',
    },
    distance_km: 6.4,
    duration_seconds: 1080,
    energy_consumed_kwh: 1.1,
    average_speed_kmh: 21.3,
    battery: { start_percent: 78.0, end_percent: 76.0 },
    route: [],
  });

  // 3. Completed trip with null energy and null end location (yesterday)
  const nullFieldsStart = new Date(now.getTime() - 28 * 60 * 60 * 1000);
  const nullFieldsEnd = new Date(nullFieldsStart.getTime() + 25 * 60 * 1000);
  trips.push({
    trip_id: 'trp_null_fields',
    status: 'completed',
    started_at: nullFieldsStart.toISOString(),
    ended_at: nullFieldsEnd.toISOString(),
    start_location: {
      latitude: 12.9716,
      longitude: 77.5946,
      description: 'Cubbon Park, Bengaluru',
    },
    end_location: null,
    distance_km: 9.8,
    duration_seconds: 1500,
    energy_consumed_kwh: null,
    average_speed_kmh: 23.5,
    battery: { start_percent: 70.0, end_percent: null },
    route: SAMPLE_ROUTE,
  });

  // 4. 25 completed trips spread across several days
  for (let i = 1; i <= 25; i++) {
    const daysAgo = Math.floor((i - 1) / 2);
    const start = new Date(now.getTime() - (daysAgo * 24 + 2 + (i % 5)) * 60 * 60 * 1000);
    const durationSec = 900 + i * 120;
    const end = new Date(start.getTime() + durationSec * 1000);
    const dist = Number((5.2 + i * 1.15).toFixed(1));
    const energy = Number((dist * 0.17).toFixed(1));
    const avgSpeed = Number(((dist / durationSec) * 3600).toFixed(1));

    trips.push({
      trip_id: `trp_${String(100 + i).padStart(4, '0')}`,
      status: 'completed',
      started_at: start.toISOString(),
      ended_at: end.toISOString(),
      start_location: {
        latitude: 12.9716,
        longitude: 77.5946,
        description: i % 2 === 0 ? 'Whitefield Main Rd, Bengaluru' : 'MG Road, Bengaluru',
      },
      end_location: {
        latitude: 12.9772,
        longitude: 77.6032,
        description: i % 2 === 0 ? 'Hebbal Flyover, Bengaluru' : 'Trinity Circle, Bengaluru',
      },
      distance_km: dist,
      duration_seconds: durationSec,
      energy_consumed_kwh: energy,
      average_speed_kmh: avgSpeed,
      battery: {
        start_percent: 80.0,
        end_percent: Number((80.0 - energy * 1.3).toFixed(1)),
      },
      route: SAMPLE_ROUTE.map((p, idx) => ({
        ...p,
        timestamp: new Date(start.getTime() + idx * Math.floor((durationSec * 1000) / SAMPLE_ROUTE.length)).toISOString(),
      })),
    });
  }

  trips.sort((a, b) => new Date(b.started_at) - new Date(a.started_at));
  return trips;
}

const FIXTURE_TRIPS = buildFixtures();

function setCorsHeaders(res) {
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader('Access-Control-Allow-Methods', 'GET, POST, PUT, PATCH, DELETE, OPTIONS');
  res.setHeader('Access-Control-Allow-Headers', 'Content-Type, Authorization');
  res.setHeader('Access-Control-Expose-Headers', 'Content-Disposition');
}

function sendJson(res, statusCode, data) {
  setCorsHeaders(res);
  res.writeHead(statusCode, { 'Content-Type': 'application/json' });
  res.end(JSON.stringify(data));
}

function sendError(res, statusCode, code, message, retryable = false, details = null) {
  const error = { code, message, retryable };
  if (details) {
    error.details = details;
  }
  sendJson(res, statusCode, { error });
}

function formatDateIso(date) {
  const y = date.getUTCFullYear();
  const m = String(date.getUTCMonth() + 1).padStart(2, '0');
  const d = String(date.getUTCDate()).padStart(2, '0');
  return `${y}-${m}-${d}`;
}

function readJsonBody(req) {
  return new Promise((resolve, reject) => {
    let body = '';
    req.on('data', (chunk) => {
      body += chunk;
      if (body.length > 1024 * 1024) {
        reject(new Error('Body too large'));
      }
    });
    req.on('end', () => {
      if (!body) {
        resolve({});
        return;
      }
      try {
        resolve(JSON.parse(body));
      } catch (err) {
        reject(err);
      }
    });
    req.on('error', reject);
  });
}

const REPORT_STORE = [];
let REPORT_SEQ = 1;

function buildNotificationFixtures() {
  const now = Date.now();
  const templates = [
    {
      type: 'LOW_BATTERY',
      category: 'BATTERY',
      title: 'Low battery alert',
      message: 'Battery level dropped to 18%. Charge soon to avoid range anxiety.',
      link: { screen: 'CHARGING', referenceId: null },
    },
    {
      type: 'CHARGING_STARTED',
      category: 'CHARGING',
      title: 'Charging started',
      message: 'DC fast charging started at 48.5 kW.',
      link: { screen: 'CHARGING', referenceId: 'ses_9s_0001' },
    },
    {
      type: 'CHARGING_COMPLETED',
      category: 'CHARGING',
      title: 'Charging completed',
      message: 'Vehicle reached your 80% target battery level.',
      link: { screen: 'CHARGING', referenceId: 'ses_9s_0001' },
    },
    {
      type: 'CHARGING_INTERRUPTED',
      category: 'CHARGING',
      title: 'Charging interrupted',
      message: 'Charging session stopped unexpectedly at 62%.',
      link: { screen: 'CHARGING', referenceId: 'ses_missing_999' },
    },
    {
      type: 'VEHICLE_UNLOCKED',
      category: 'VEHICLE',
      title: 'Vehicle unlocked',
      message: 'Doors were unlocked via companion app.',
      link: { screen: 'CONTROLS', referenceId: null },
    },
    {
      type: 'COMMAND_FAILED',
      category: 'REMOTE_OPERATION',
      title: 'Remote command failed',
      message: 'Lock command failed because the vehicle is in motion.',
      link: { screen: 'CONTROLS', referenceId: 'cmd_9001' },
    },
    {
      type: 'COMMAND_TIMED_OUT',
      category: 'REMOTE_OPERATION',
      title: 'Remote command timed out',
      message: 'Cabin preconditioning did not acknowledge within 60s.',
      link: { screen: 'CONTROLS', referenceId: 'cmd_9002' },
    },
    {
      type: 'VEHICLE_OFFLINE',
      category: 'CONNECTIVITY',
      title: 'Vehicle offline',
      message: 'No telemetry heartbeat received in the last 15 minutes.',
      link: { screen: 'LOCATION', referenceId: null },
    },
    {
      type: 'CONNECTIVITY_RESTORED',
      category: 'CONNECTIVITY',
      title: 'Connectivity restored',
      message: 'Vehicle reconnected to the cloud platform.',
      link: { screen: 'HOME', referenceId: null },
    },
    {
      type: 'TRIP_COMPLETED',
      category: 'VEHICLE',
      title: 'Trip completed',
      message: 'Completed an 18.4 km trip with 3.1 kWh consumed.',
      link: { screen: 'TRIPS', referenceId: 'trp_0101' },
    },
  ];

  const items = [];
  for (let i = 0; i < 45; i++) {
    const tpl = templates[i % templates.length];
    const vehicleId = i % 3 === 0 ? 'veh_9S0002' : 'veh_9S0001';
    const occurredAt = new Date(now - i * 4 * 3600 * 1000 - (i % 5) * 180000).toISOString();
    const isUnread = i < 14 ? (i % 3 !== 2) : (i % 5 === 0);

    let link = tpl.link;
    if (i === 1) {
      link = { screen: 'TRIPS', referenceId: 'trp_missing_999' };
    } else if (i === 2) {
      link = { screen: 'DRIVING_ENERGY', referenceId: null };
    } else if (i === 4) {
      link = { screen: 'PROFILE', referenceId: null };
    }

    items.push({
      notificationId: `notif_${String(i + 1).padStart(3, '0')}`,
      vehicleId,
      type: tpl.type,
      category: tpl.category,
      title: tpl.title,
      message: `${tpl.message} (#${i + 1})`,
      occurredAt,
      read: !isUnread,
      link,
    });
  }
  return items;
}

const NOTIFICATION_STORE = buildNotificationFixtures();

function handleNotificationsRequest(req, res, parsedUrl) {
  const pathname = parsedUrl.pathname.replace(/^\/api\/v1/, '');

  if (pathname === '/notifications/unread-count' && req.method === 'GET') {
    const q = parsedUrl.query || {};
    const vid = q.vehicleId ? String(q.vehicleId) : null;
    const count = NOTIFICATION_STORE.filter((n) => !n.read && (!vid || n.vehicleId === vid)).length;
    sendJson(res, 200, { unreadCount: count });
    return true;
  }

  if (pathname === '/notifications/delete' && req.method === 'POST') {
    readJsonBody(req)
      .then((body) => {
        const ids = Array.isArray(body && body.notificationIds) ? body.notificationIds : [];
        const idSet = new Set(ids.map(String));
        let deletedCount = 0;
        for (let i = NOTIFICATION_STORE.length - 1; i >= 0; i--) {
          if (idSet.has(NOTIFICATION_STORE[i].notificationId)) {
            NOTIFICATION_STORE.splice(i, 1);
            deletedCount++;
          }
        }
        sendJson(res, 200, { deletedCount });
      })
      .catch((err) => {
        sendJson(res, 400, {
          error: { code: 'VALIDATION_ERROR', message: err.message },
        });
      });
    return true;
  }

  if (pathname === '/notifications/read-all' && req.method === 'POST') {
    readJsonBody(req)
      .then((body) => {
        const vid = body && body.vehicleId ? String(body.vehicleId) : null;
        let updatedCount = 0;
        for (const n of NOTIFICATION_STORE) {
          if (!n.read && (!vid || n.vehicleId === vid)) {
            n.read = true;
            updatedCount++;
          }
        }
        sendJson(res, 200, { updatedCount });
      })
      .catch((err) => {
        sendJson(res, 400, {
          error: { code: 'VALIDATION_ERROR', message: err.message },
        });
      });
    return true;
  }

  const singleMatch = pathname.match(/^\/notifications\/([^/]+)$/);
  if (singleMatch) {
    const id = decodeURIComponent(singleMatch[1]);
    const idx = NOTIFICATION_STORE.findIndex((n) => n.notificationId === id);

    if (req.method === 'DELETE') {
      if (idx === -1) {
        sendJson(res, 404, {
          error: { code: 'NOT_FOUND', message: `Notification ${id} not found` },
        });
        return true;
      }
      NOTIFICATION_STORE.splice(idx, 1);
      sendJson(res, 200, { deleted: true });
      return true;
    }

    if (req.method === 'GET') {
      if (idx === -1) {
        sendJson(res, 404, {
          error: { code: 'NOT_FOUND', message: `Notification ${id} not found` },
        });
        return true;
      }
      sendJson(res, 200, NOTIFICATION_STORE[idx]);
      return true;
    }

    if (req.method === 'PATCH') {
      readJsonBody(req)
        .then((body) => {
          if (!body || typeof body.read !== 'boolean') {
            sendJson(res, 400, {
              error: { code: 'VALIDATION_ERROR', message: 'Field "read" must be a boolean' },
            });
            return;
          }
          if (idx === -1) {
            sendJson(res, 404, {
              error: { code: 'NOT_FOUND', message: `Notification ${id} not found` },
            });
            return;
          }
          NOTIFICATION_STORE[idx].read = body.read;
          sendJson(res, 200, NOTIFICATION_STORE[idx]);
        })
        .catch((err) => {
          sendJson(res, 400, {
            error: { code: 'VALIDATION_ERROR', message: err.message },
          });
        });
      return true;
    }
  }

  if (pathname === '/notifications' && req.method === 'GET') {
    const q = parsedUrl.query || {};
    const page = Math.max(1, parseInt(q.page || '1', 10) || 1);
    const pageSize = Math.max(1, Math.min(100, parseInt(q.pageSize || q.page_size || '20', 10) || 20));
    const vid = q.vehicle_id || q.vehicleId ? String(q.vehicle_id || q.vehicleId) : null;
    const category = q.category ? String(q.category).toUpperCase() : null;
    const rawRead = q.is_read !== undefined ? q.is_read : q.read;
    const readParam = rawRead !== undefined ? String(rawRead).toLowerCase() : null;
    const fromMs = q.from ? Date.parse(String(q.from)) : null;
    const toMs = q.to ? Date.parse(String(q.to)) : null;
    const sort = q.sort ? String(q.sort) : '-occurredAt';

    let filtered = NOTIFICATION_STORE.slice();
    if (vid) {
      filtered = filtered.filter((n) => n.vehicleId === vid);
    }
    if (category) {
      filtered = filtered.filter((n) => n.category === category);
    }
    if (readParam === 'true' || readParam === 'false') {
      const wantRead = readParam === 'true';
      filtered = filtered.filter((n) => n.read === wantRead);
    }
    if (fromMs && !Number.isNaN(fromMs)) {
      filtered = filtered.filter((n) => Date.parse(n.occurredAt) >= fromMs);
    }
    if (toMs && !Number.isNaN(toMs)) {
      filtered = filtered.filter((n) => Date.parse(n.occurredAt) <= toMs);
    }

    filtered.sort((a, b) => {
      const diff = Date.parse(b.occurredAt) - Date.parse(a.occurredAt);
      return sort === 'occurredAt' ? -diff : diff;
    });

    const totalItems = filtered.length;
    const totalPages = Math.max(1, Math.ceil(totalItems / pageSize));
    const offset = (page - 1) * pageSize;
    const pageItems = filtered.slice(offset, offset + pageSize);

    sendJson(res, 200, {
      notifications: pageItems,
      pagination: {
        page,
        pageSize,
        totalItems,
        totalPages,
      },
    });
    return true;
  }

  return false;
}

function buildAnalyticsSummary(periodType, fromParam, toParam) {
  const now = new Date();
  const todayStr = formatDateIso(now);

  if (periodType === 'day') {
    const baseDay = todayStr;
    return {
      period: { type: 'day', from: baseDay, to: baseDay },
      summary: {
        total_distance_km: 34.6,
        trip_count: 3,
        total_driving_time_seconds: 3120,
        average_speed_kmh: 39.9,
        total_energy_kwh: 6.1,
        efficiency_kwh_per_100km: 17.6,
      },
      trend: {
        granularity: 'hour',
        points: [
          { date: `${baseDay}T08:00:00Z`, energy_kwh: 2.1, distance_km: 12.0, trip_ids: ['trp_0101'] },
          { date: `${baseDay}T10:00:00Z`, energy_kwh: null, distance_km: null, trip_ids: [] },
          { date: `${baseDay}T13:00:00Z`, energy_kwh: 1.6, distance_km: 9.2, trip_ids: ['trp_0102'] },
          { date: `${baseDay}T18:00:00Z`, energy_kwh: 2.4, distance_km: 13.4, trip_ids: ['trp_0103'] },
        ],
      },
    };
  }

  if (periodType === 'month') {
    const start = new Date(now.getTime() - 29 * 86400000);
    const w1 = formatDateIso(start);
    const w2 = formatDateIso(new Date(start.getTime() + 7 * 86400000));
    const w3 = formatDateIso(new Date(start.getTime() + 14 * 86400000));
    const w4 = formatDateIso(new Date(start.getTime() + 21 * 86400000));
    return {
      period: { type: 'month', from: w1, to: todayStr },
      summary: {
        total_distance_km: 412.8,
        trip_count: 28,
        total_driving_time_seconds: 34200,
        average_speed_kmh: 43.4,
        total_energy_kwh: 71.4,
        efficiency_kwh_per_100km: 17.3,
      },
      trend: {
        granularity: 'week',
        points: [
          { date: w1, energy_kwh: 18.2, distance_km: 105.4, trip_ids: ['trp_0101', 'trp_0102'] },
          { date: w2, energy_kwh: 15.6, distance_km: 91.0, trip_ids: ['trp_0103'] },
          { date: w3, energy_kwh: null, distance_km: null, trip_ids: [] },
          { date: w4, energy_kwh: 37.6, distance_km: 216.4, trip_ids: ['trp_0104', 'trp_0105'] },
        ],
      },
    };
  }

  if (periodType === 'custom') {
    const fromStr = fromParam || formatDateIso(new Date(now.getTime() - 6 * 86400000));
    const toStr = toParam || todayStr;
    if (fromStr <= '2020-12-31') {
      return {
        period: { type: 'custom', from: fromStr, to: toStr },
        summary: {
          total_distance_km: null,
          trip_count: 0,
          total_driving_time_seconds: null,
          average_speed_kmh: null,
          total_energy_kwh: null,
          efficiency_kwh_per_100km: null,
        },
        trend: { granularity: 'day', points: [] },
      };
    }
    return {
      period: { type: 'custom', from: fromStr, to: toStr },
      summary: {
        total_distance_km: 86.4,
        trip_count: 5,
        total_driving_time_seconds: 7500,
        average_speed_kmh: 41.5,
        total_energy_kwh: 14.8,
        efficiency_kwh_per_100km: 17.1,
      },
      trend: {
        granularity: 'day',
        points: [
          { date: fromStr, energy_kwh: 6.2, distance_km: 36.1, trip_ids: ['trp_0101', 'trp_0102'] },
          { date: toStr, energy_kwh: 8.6, distance_km: 50.3, trip_ids: ['trp_0103'] },
        ],
      },
    };
  }

  // Default: week (7 days, 1 null day, 1 day with 2 tripIds, 1 day with 1 tripId)
  const start = new Date(now.getTime() - 6 * 86400000);
  const days = Array.from({ length: 7 }, (_, i) =>
    formatDateIso(new Date(start.getTime() + i * 86400000))
  );
  return {
    period: { type: 'week', from: days[0], to: days[6] },
    summary: {
      total_distance_km: 124.5,
      trip_count: 8,
      total_driving_time_seconds: 10800,
      average_speed_kmh: 41.5,
      total_energy_kwh: 21.3,
      efficiency_kwh_per_100km: 17.1,
    },
    trend: {
      granularity: 'day',
      points: [
        { date: days[0], energy_kwh: 3.1, distance_km: 18.2, trip_ids: ['trp_0101', 'trp_0102'] },
        { date: days[1], energy_kwh: 4.5, distance_km: 26.4, trip_ids: ['trp_0103'] },
        { date: days[2], energy_kwh: null, distance_km: null, trip_ids: [] },
        { date: days[3], energy_kwh: 2.8, distance_km: 16.0, trip_ids: [] },
        { date: days[4], energy_kwh: 5.2, distance_km: 30.1, trip_ids: ['trp_0104', 'trp_0105'] },
        { date: days[5], energy_kwh: 3.4, distance_km: 20.3, trip_ids: ['trp_0106'] },
        { date: days[6], energy_kwh: 2.3, distance_km: 13.5, trip_ids: ['trp_0107'] },
      ],
    },
  };
}

function buildTinyPdf(report) {
  const title = `XEV 9S ${report.report_type.toUpperCase()} Report (${report.from} to ${report.to})`;
  const body = `%PDF-1.4
1 0 obj << /Type /Catalog /Pages 2 0 R >> endobj
2 0 obj << /Type /Pages /Kids [3 0 R] /Count 1 >> endobj
3 0 obj << /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >> endobj
4 0 obj << /Length ${44 + title.length} >> stream
BT /F1 14 Tf 50 720 Td (${title}) Tj ET
endstream endobj
5 0 obj << /Type /Font /Subtype /Type1 /BaseFont /Helvetica >> endobj
xref
0 6
0000000000 65535 f 
0000000009 00000 n 
0000000058 00000 n 
0000000115 00000 n 
0000000241 00000 n 
0000000335 00000 n 
trailer << /Size 6 /Root 1 0 R >>
startxref
405
%%EOF`;
  return Buffer.from(body, 'utf8');
}

function buildCsv(report) {
  const rows = [
    'report_id,vehicle_id,report_type,from,to,distance_km,energy_kwh',
    `${report.report_id},${report.vehicle_id},${report.report_type},${report.from},${report.to},124.5,21.3`,
  ];
  return Buffer.from(rows.join('\n'), 'utf8');
}

function handleAnalyticsAndReports(req, res, parsedUrl) {
  const pathname = parsedUrl.pathname.replace(/^\/api\/v1/, '');
  const q = parsedUrl.query || {};

  const analyticsMatch = pathname.match(/^\/vehicles\/([^/]+)\/analytics\/summary$/);
  if (analyticsMatch && req.method === 'GET') {
    const period = String(q.period || 'WEEK').toUpperCase();
    if (period === 'CUSTOM') {
      if (!q.from || !q.to) {
        sendError(res, 400, 'VALIDATION_ERROR', 'from and to are required for custom period.');
        return true;
      }
      if (String(q.to) < String(q.from)) {
        sendError(res, 400, 'VALIDATION_ERROR', 'Start date must be on or before end date.');
        return true;
      }
    }
    sendJson(res, 200, {
      success: true,
      data: buildAnalyticsSummary(period.toLowerCase(), q.from, q.to),
      meta: { requestId: `req_${Date.now()}`, timestamp: new Date().toISOString() },
      error: null,
    });
    return true;
  }

  if (pathname === '/reports' && req.method === 'POST') {
    readJsonBody(req)
      .then((body) => {
        const vehicleId = body.vehicle_id || body.vehicleId;
        const reportType = String(body.report_type || body.reportType || 'trip').toLowerCase();
        const format = String(body.format || 'pdf').toLowerCase();
        const from = String(body.from || '');
        const to = String(body.to || '');

        if (!vehicleId || !from || !to || to < from) {
          sendError(res, 400, 'VALIDATION_ERROR', 'Invalid report request parameters.');
          return;
        }

        const reportId = `rpt_${String(REPORT_SEQ++).padStart(4, '0')}`;
        const nowIso = new Date().toISOString();
        const report = {
          report_id: reportId,
          vehicle_id: vehicleId,
          report_type: reportType,
          format,
          from,
          to,
          status: 'requested',
          requested_at: nowIso,
          completed_at: null,
          failure_reason: null,
          download_url: null,
        };
        REPORT_STORE.unshift(report);

        const shouldFail =
          reportType === 'energy' && format === 'csv' && from < '2020-01-01';

        setTimeout(() => {
          report.status = 'processing';
        }, 3000);

        setTimeout(() => {
          if (shouldFail) {
            report.status = 'failed';
            report.completed_at = new Date().toISOString();
            report.failure_reason = 'No data available for the requested range';
          } else {
            report.status = 'completed';
            report.completed_at = new Date().toISOString();
            report.download_url = `/reports/${reportId}/download`;
          }
        }, 8000);

        sendJson(res, 202, report);
      })
      .catch(() => {
        sendError(res, 400, 'VALIDATION_ERROR', 'Malformed JSON request body.');
      });
    return true;
  }

  if (pathname === '/reports' && req.method === 'GET') {
    const page = Math.max(1, parseInt(q.page || '1', 10) || 1);
    const pageSize = Math.max(1, Math.min(100, parseInt(q.page_size || q.pageSize || '20', 10) || 20));
    const vehicleFilter = q.vehicle_id || q.vehicleId || null;
    const statusFilter = q.status ? String(q.status).toLowerCase() : null;

    let filtered = REPORT_STORE;
    if (vehicleFilter) {
      filtered = filtered.filter((r) => r.vehicle_id === vehicleFilter);
    }
    if (statusFilter) {
      filtered = filtered.filter((r) => r.status === statusFilter);
    }

    const totalItems = filtered.length;
    const totalPages = Math.max(1, Math.ceil(totalItems / pageSize));
    const offset = (page - 1) * pageSize;
    const items = filtered.slice(offset, offset + pageSize);

    sendJson(res, 200, {
      reports: items,
      pagination: {
        page,
        page_size: pageSize,
        total_items: totalItems,
        total_pages: totalPages,
      },
    });
    return true;
  }

  const downloadMatch = pathname.match(/^\/reports\/([^/]+)\/download$/);
  if (downloadMatch && req.method === 'GET') {
    const reportId = downloadMatch[1];
    const report = REPORT_STORE.find((r) => r.report_id === reportId);
    if (!report) {
      sendError(res, 404, 'NOT_FOUND', `Report ${reportId} not found.`);
      return true;
    }
    if (report.status !== 'completed') {
      sendError(res, 409, 'REPORT_NOT_READY', 'Report is not ready yet.', true);
      return true;
    }
    const isCsv = report.format === 'csv';
    const content = isCsv ? buildCsv(report) : buildTinyPdf(report);
    const filename = `xev9s_${report.report_type}_${report.from}_${report.to}.${report.format}`;
    setCorsHeaders(res);
    res.writeHead(200, {
      'Content-Type': isCsv ? 'text/csv; charset=utf-8' : 'application/pdf',
      'Content-Disposition': `attachment; filename="${filename}"`,
      'Content-Length': content.length,
    });
    res.end(content);
    return true;
  }

  const getReportMatch = pathname.match(/^\/reports\/([^/]+)$/);
  if (getReportMatch && req.method === 'GET') {
    const reportId = getReportMatch[1];
    const report = REPORT_STORE.find((r) => r.report_id === reportId);
    if (!report) {
      sendError(res, 404, 'NOT_FOUND', `Report ${reportId} not found.`);
      return true;
    }
    sendJson(res, 200, report);
    return true;
  }

  return false;
}

function toTripSummary(detail) {
  const { average_speed_kmh, battery, route, ...summary } = detail;
  return summary;
}

function handleTripsRequest(req, res, parsedUrl) {
  const pathname = parsedUrl.pathname.replace(/^\/api\/v1/, '');

  const detailMatch = pathname.match(/^\/vehicles\/([^/]+)\/trips\/([^/]+)$/);
  if (detailMatch && req.method === 'GET') {
    const tripId = detailMatch[2];
    const found = FIXTURE_TRIPS.find((t) => t.trip_id === tripId);
    if (!found) {
      sendJson(res, 404, { detail: `Trip ${tripId} not found` });
      return true;
    }
    sendJson(res, 200, found);
    return true;
  }

  const listMatch = pathname.match(/^\/vehicles\/([^/]+)\/trips$/);
  if (listMatch && req.method === 'GET') {
    const q = parsedUrl.query || {};
    const page = Math.max(1, parseInt(q.page || '1', 10) || 1);
    const pageSize = Math.max(1, Math.min(100, parseInt(q.pageSize || q.page_size || '20', 10) || 20));
    const statusFilter = q.status ? String(q.status).toLowerCase() : null;
    const fromDate = q.from ? Date.parse(String(q.from)) : null;
    const toDate = q.to ? Date.parse(String(q.to)) : null;

    let filtered = FIXTURE_TRIPS;
    if (statusFilter) {
      filtered = filtered.filter((t) => t.status === statusFilter);
    }
    if (fromDate && !Number.isNaN(fromDate)) {
      filtered = filtered.filter((t) => Date.parse(t.started_at) >= fromDate);
    }
    if (toDate && !Number.isNaN(toDate)) {
      filtered = filtered.filter((t) => Date.parse(t.started_at) <= toDate);
    }

    const totalItems = filtered.length;
    const totalPages = Math.max(1, Math.ceil(totalItems / pageSize));
    const offset = (page - 1) * pageSize;
    const pageItems = filtered.slice(offset, offset + pageSize).map(toTripSummary);

    sendJson(res, 200, {
      trips: pageItems,
      pagination: {
        page,
        page_size: pageSize,
        total_items: totalItems,
        total_pages: totalPages,
      },
    });
    return true;
  }

  return false;
}

const ALL_NOTIFICATION_TYPES = [
  'LOW_BATTERY',
  'CHARGING_STARTED',
  'CHARGING_COMPLETED',
  'CHARGING_INTERRUPTED',
  'VEHICLE_UNLOCKED',
  'COMMAND_FAILED',
  'COMMAND_TIMED_OUT',
  'VEHICLE_OFFLINE',
  'CONNECTIVITY_RESTORED',
  'TRIP_COMPLETED',
];

const PROFILE_STORE = {
  userId: 'usr_demo_001',
  name: 'Aarav Mehta',
  email: 'aarav.mehta@xev9s.dev',
  createdAt: '2026-01-15T08:30:00.000Z',
  vehicles: [
    {
      vehicleId: 'veh_xev9s_01',
      name: 'My XEV 9S',
      model: 'XEV 9S Pack Three',
      identifier: 'VIN-XEV9S-001',
      associationStatus: 'ASSOCIATED',
      connectivity: 'ONLINE',
    },
    {
      vehicleId: 'veh_xev9s_02',
      name: 'City Commuter',
      model: 'XEV 9S Pack Two',
      identifier: 'VIN-XEV9S-002',
      associationStatus: 'ASSOCIATED',
      connectivity: 'OFFLINE',
    },
  ],
};

let PREFERENCES_STORE = {
  notifications: {
    enabledTypes: [...ALL_NOTIFICATION_TYPES],
    lowBatteryThresholdPercent: 20,
  },
  units: {
    distance: 'KM',
    temperature: 'CELSIUS',
  },
};

function handleProfileAndPreferences(req, res, parsedUrl) {
  const pathname = parsedUrl.pathname.replace(/^\/api\/v1/, '');

  if (pathname === '/users/me' && req.method === 'GET') {
    sendJson(res, 200, PROFILE_STORE);
    return true;
  }

  if (pathname === '/users/me' && req.method === 'PATCH') {
    readJsonBody(req)
      .then((body) => {
        const rawName = typeof body.name === 'string' ? body.name.trim() : '';
        if (!rawName) {
          sendError(res, 400, 'VALIDATION_ERROR', 'Validation failed.', false, [
            { field: 'name', issue: 'Name is required.' },
          ]);
          return;
        }
        if (rawName.length > 100) {
          sendError(res, 400, 'VALIDATION_ERROR', 'Validation failed.', false, [
            { field: 'name', issue: 'Name must not exceed 100 characters.' },
          ]);
          return;
        }
        PROFILE_STORE.name = rawName;
        sendJson(res, 200, PROFILE_STORE);
      })
      .catch(() => {
        sendError(res, 400, 'VALIDATION_ERROR', 'Invalid JSON body.');
      });
    return true;
  }

  if (pathname === '/users/me/preferences' && req.method === 'GET') {
    const forceFail =
      process.env.FAIL_PREFS_GET === '1' ||
      req.headers['x-fail-prefs-get'] === '1';
    if (forceFail) {
      sendError(res, 500, 'INTERNAL_ERROR', 'Failed to load preferences.', true);
      return true;
    }
    sendJson(res, 200, PREFERENCES_STORE);
    return true;
  }

  if (pathname === '/users/me/preferences' && req.method === 'PUT') {
    readJsonBody(req)
      .then((body) => {
        const notifications = body && body.notifications;
        const units = body && body.units;
        const details = [];

        if (!notifications || typeof notifications !== 'object') {
          details.push({ field: 'notifications', issue: 'REQUIRED' });
        } else {
          const threshold = notifications.lowBatteryThresholdPercent;
          if (typeof threshold !== 'number' || !Number.isInteger(threshold) || threshold < 5 || threshold > 50) {
            details.push({
              field: 'notifications.lowBatteryThresholdPercent',
              issue: 'Must be an integer between 5 and 50.',
            });
          }
          if (!Array.isArray(notifications.enabledTypes)) {
            details.push({ field: 'notifications.enabledTypes', issue: 'Must be an array.' });
          }
        }

        if (!units || typeof units !== 'object') {
          details.push({ field: 'units', issue: 'REQUIRED' });
        } else {
          if (!['KM', 'MILES'].includes(units.distance)) {
            details.push({ field: 'units.distance', issue: 'Must be KM or MILES.' });
          }
          if (!['CELSIUS', 'FAHRENHEIT'].includes(units.temperature)) {
            details.push({ field: 'units.temperature', issue: 'Must be CELSIUS or FAHRENHEIT.' });
          }
        }

        if (details.length > 0) {
          sendError(res, 400, 'VALIDATION_ERROR', 'Validation failed.', false, details);
          return;
        }

        PREFERENCES_STORE = {
          notifications: {
            enabledTypes: notifications.enabledTypes.filter((t) =>
              ALL_NOTIFICATION_TYPES.includes(t)
            ),
            lowBatteryThresholdPercent: notifications.lowBatteryThresholdPercent,
          },
          units: {
            distance: units.distance,
            temperature: units.temperature,
          },
        };
        sendJson(res, 200, PREFERENCES_STORE);
      })
      .catch(() => {
        sendError(res, 400, 'VALIDATION_ERROR', 'Invalid JSON body.');
      });
    return true;
  }

  return false;
}

function proxyToPrism(req, res) {
  const options = {
    hostname: PRISM_HOST,
    port: PRISM_PORT,
    path: req.url,
    method: req.method,
    headers: { ...req.headers, host: `${PRISM_HOST}:${PRISM_PORT}` },
  };

  const proxyReq = http.request(options, (proxyRes) => {
    const headers = { ...proxyRes.headers };
    headers['access-control-allow-origin'] = '*';
    headers['access-control-allow-methods'] = 'GET, POST, PUT, PATCH, DELETE, OPTIONS';
    headers['access-control-allow-headers'] = 'Content-Type, Authorization';
    headers['access-control-expose-headers'] = 'Content-Disposition';
    res.writeHead(proxyRes.statusCode || 502, headers);
    proxyRes.pipe(res, { end: true });
  });

  proxyReq.on('error', (err) => {
    sendJson(res, 502, { detail: `Prism upstream error: ${err.message}` });
  });

  req.pipe(proxyReq, { end: true });
}

const server = http.createServer((req, res) => {
  if (req.method === 'OPTIONS') {
    setCorsHeaders(res);
    res.writeHead(204);
    res.end();
    return;
  }

  const parsedUrl = url.parse(req.url || '/', true);
  if (handleProfileAndPreferences(req, res, parsedUrl)) {
    return;
  }
  if (handleNotificationsRequest(req, res, parsedUrl)) {
    return;
  }
  if (handleAnalyticsAndReports(req, res, parsedUrl)) {
    return;
  }
  if (handleTripsRequest(req, res, parsedUrl)) {
    return;
  }

  proxyToPrism(req, res);
});

server.listen(GATEWAY_PORT, () => {
  console.log(`[MockGateway] Listening on http://localhost:${GATEWAY_PORT}`);
  console.log(`[MockGateway] Serving UC-06 Trips fixtures (${FIXTURE_TRIPS.length} trips) and proxying other routes to http://${PRISM_HOST}:${PRISM_PORT}`);
});
