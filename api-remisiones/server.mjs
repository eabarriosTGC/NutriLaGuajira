import { createServer } from 'node:http';
import { pathToFileURL } from 'node:url';

class ApiError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

const validId = value => /^[a-zA-Z0-9_-]{1,150}$/.test(value);
const textValue = value => ({ stringValue: value });
const field = (doc, key) => doc.fields?.[key]?.stringValue;
const dateField = (doc, key) => doc.fields?.[key]?.timestampValue ?? field(doc, key);
const summary = doc => ({
  id: doc.name.split('/').at(-1),
  estado: field(doc, 'estado'),
  comunidad: field(doc, 'comunidad'),
  clasificacion: field(doc, 'clasificacion'),
  fechaEvaluacion: dateField(doc, 'fechaEvaluacion'),
});
const receipt = doc => ({
  id: doc.name.split('/').at(-1),
  estado: field(doc, 'estado'),
  confirmadaPor: field(doc, 'confirmadaPor'),
  confirmadaEn: dateField(doc, 'confirmadaEn'),
});

export function settings(env) {
  const project = env.FIREBASE_PROJECT_ID;
  const key = env.FIREBASE_WEB_API_KEY;
  const ips = new Map(Object.entries(JSON.parse(env.IPS_RECEPTORES_JSON || '{}')));
  if (!project || !/^[a-z0-9-]+$/.test(project) || !key || !ips.size ||
      [...ips].some(([uid, name]) => !uid || typeof name !== 'string' || !name.trim())) {
    throw new Error('Configura proyecto, clave web y mapa de receptores institucionales.');
  }
  const auth = env.FIREBASE_AUTH_EMULATOR_HOST;
  const db = env.FIRESTORE_EMULATOR_HOST;
  if (auth || db) {
    const local = host => /^127\.0\.0\.1:[0-9]{1,5}$/.test(host);
    if (!local(auth) || !local(db) || !project.startsWith('demo-')) {
      throw new Error('Usa ambos emuladores en 127.0.0.1 y un proyecto demo-.');
    }
  }
  return { ips, project, key,
    auth: auth ? 'http://' + auth + '/identitytoolkit.googleapis.com' : 'https://identitytoolkit.googleapis.com',
    db: db ? 'http://' + db : 'https://firestore.googleapis.com',
  };
}

export function createApi(config, transport = fetch) {
  const root = 'projects/' + config.project + '/databases/(default)/documents';
  const docs = config.db + '/v1/' + root;

  async function call(url, options) {
    try {
      const response = await transport(url, { ...options, redirect: 'error', signal: AbortSignal.timeout(10000) });
      return { status: response.status, data: await response.json() };
    } catch {
      throw new ApiError(503, 'Servicio de Firebase temporalmente inaccesible.');
    }
  }
  async function database(url, token, body) {
    const headers = { authorization: 'Bearer ' + token, 'content-type': 'application/json' };
    const result = await call(url, { headers, method: body ? 'POST' : 'GET', body: JSON.stringify(body) });
    if (result.status < 300) return result.data;
    const reason = result.data.error?.status;
    if (reason === 'ABORTED' || reason === 'FAILED_PRECONDITION' && url.endsWith(':commit')) {
      throw new ApiError(409, 'Actualización concurrente.');
    }
    if (result.status === 401) throw new ApiError(401, 'Sesión inválida.');
    if ([403, 404].includes(result.status)) throw new ApiError(404, 'Remisión no disponible.');
    throw new ApiError(503, 'Consulta temporalmente no disponible.');
  }
  async function authenticate(header) {
    const match = /^Bearer ([A-Za-z0-9_.-]+)$/i.exec(header || '');
    if (!match) throw new ApiError(401, 'Se requiere un ID token de Firebase.');
    const token = match[1];
    const { status, data } = await call(config.auth + '/v1/accounts:lookup?key=' + encodeURIComponent(config.key), {
      method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ idToken: token }),
    });
    if (status === 429 || status >= 500) throw new ApiError(503, 'Autenticación temporalmente inaccesible.');
    const user = data.users?.[0];
    if (status !== 200 || !user?.localId || user.disabled) throw new ApiError(401, 'Sesión inválida.');
    if (!config.ips.has(user.localId)) throw new ApiError(403, 'Cuenta sin habilitación institucional.');
    return { uid: user.localId, token };
  }
  const docName = id => root + '/remisiones/' + id;
  async function list(params, { uid, token }) {
    const limit = Number(params.get('limite') ?? 50);
    const after = params.get('despues');
    if ((params.get('estado') ?? 'pendiente') !== 'pendiente' ||
        !Number.isInteger(limit) || limit < 1 || limit > 100 || (after !== null && !validId(after)) ||
        [...params.keys()].some(k => !['estado', 'limite', 'despues'].includes(k) || params.getAll(k).length !== 1)) {
      throw new ApiError(400, 'Parámetros de bandeja inválidos.');
    }
    const filters = [['receptorUid', uid], ['estado', 'PENDIENTE']].map(([fieldPath, value]) => ({
      fieldFilter: { field: { fieldPath }, op: 'EQUAL', value: textValue(value) },
    }));
    const query = { from: [{ collectionId: 'remisiones' }],
      where: { compositeFilter: { op: 'AND', filters } },
      orderBy: [{ field: { fieldPath: '__name__' }, direction: 'ASCENDING' }], limit: limit + 1 };
    if (after) query.startAt = { values: [{ referenceValue: docName(after) }], before: false };
    const rows = await database(docs + ':runQuery', token, { structuredQuery: query });
    const records = rows.flatMap(row => row.document ? [row.document] : []);
    const items = records.slice(0, limit).map(summary);
    return { remisiones: items, siguiente: records.length > limit ? items.at(-1).id : null };
  }
  async function acknowledge(id, { uid, token }) {
    const url = docs + '/remisiones/' + id;
    for (let attempt = 0; attempt < 3; attempt++) {
      const doc = await database(url, token);
      if (field(doc, 'receptorUid') !== uid) throw new ApiError(404, 'Remisión no disponible.');
      const state = field(doc, 'estado');
      if (state === 'RECIBIDA') return receipt(doc);
      if (state !== 'PENDIENTE') throw new ApiError(409, 'Estado incompatible.');
      const fields = { estado: textValue('RECIBIDA'), confirmadaPor: textValue(uid),
        confirmadaPorNombre: textValue(field(doc, 'receptorNombre') || config.ips.get(uid)) };
      try {
        const result = await database(docs + ':commit', token, { writes: [{
          update: { name: docName(id), fields }, updateMask: { fieldPaths: Object.keys(fields) },
          currentDocument: { updateTime: doc.updateTime },
          updateTransforms: ['confirmadaEn', 'actualizadaEn'].map(fieldPath => ({ fieldPath, setToServerValue: 'REQUEST_TIME' })),
        }] });
        return { id, estado: 'RECIBIDA', confirmadaPor: uid, confirmadaEn: result.writeResults[0].transformResults[0].timestampValue };
      } catch (error) {
        if (error.status !== 409 && error.status !== 404) throw error;
        // Un acuse móvil simultáneo puede invalidar la precondición o la regla de transición.
        const latest = await database(url, token);
        if (field(latest, 'receptorUid') === uid && field(latest, 'estado') === 'RECIBIDA') return receipt(latest);
        if (error.status !== 409) throw error;
      }
    }
    throw new ApiError(409, 'Reintenta tras una actualización concurrente.');
  }
  return createServer(async (req, res) => {
    res.setHeader('cache-control', 'no-store');
    res.setHeader('content-type', 'application/json; charset=utf-8');
    try {
      const url = new URL(req.url, 'http://localhost');
      const inbox = url.pathname === '/v1/remisiones';
      const ack = /^\/v1\/remisiones\/([A-Za-z0-9_-]{1,150})\/acuse$/.exec(url.pathname);
      if (!inbox && !ack) throw new ApiError(404, 'Ruta desconocida.');
      const method = inbox ? 'GET' : 'PUT';
      if (req.method !== method) {
        res.setHeader('allow', method);
        throw new ApiError(405, 'Método no permitido.');
      }
      if (req.headers['transfer-encoding'] || Number(req.headers['content-length'] || 0) !== 0 ||
          (ack && url.search)) throw new ApiError(400, 'Solicitud inesperada.');
      const user = await authenticate(req.headers.authorization);
      const result = inbox ? await list(url.searchParams, user) : await acknowledge(ack[1], user);
      res.end(JSON.stringify(result));
    } catch (error) {
      res.statusCode = error instanceof ApiError ? error.status : 500;
      res.end(JSON.stringify({ error: error instanceof ApiError ? error.message : 'Error interno.' }));
    }
  });
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  createApi(settings(process.env)).listen(Number(process.env.PORT || 8787), '127.0.0.1');
}
