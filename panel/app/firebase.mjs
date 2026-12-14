// Los dos orígenes son fijos. El navegador solo transmite la contraseña a Auth.
const auth =
  "https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword";
const base =
  "https://firestore.googleapis.com/v1/projects/nutrilaguajira/databases/(default)/documents/promotores/";
const campos = {
  evaluaciones: ["promotorUid", "fecha", "color"],
  seguimientos: [
    "promotorUid",
    "ninoUuid",
    "orden",
    "anteriorUuid",
    "accion",
    "proxima",
  ],
};
export class Fallo extends Error {}
async function solicitar(url, init) {
  const r = await fetch(url, {
    ...init,
    cache: "no-store",
    credentials: "omit",
    referrerPolicy: "no-referrer",
    redirect: "error",
  });
  if (!r.ok) {
    if (r.status === 429)
      throw new Fallo(
        "Hay demasiados intentos. Vuelve a intentarlo más tarde.",
      );
    if (init.method === "POST")
      throw new Fallo(
        r.status === 400
          ? "No se pudo iniciar sesión. Verifica tu correo y contraseña."
          : "Firebase no pudo autorizar este acceso.",
      );
    if (r.status === 401)
      throw new Fallo("La sesión caducó. Vuelve a ingresar.");
    if (r.status === 403)
      throw new Fallo(
        "Firebase denegó la lectura. Revisa los permisos de la cuenta.",
      );
    throw new Fallo("No se pudo confirmar la lectura del servidor.");
  }
  return r.json();
}
export async function entrar(key, email, password, signal) {
  const r = await solicitar(auth + "?key=" + encodeURIComponent(key), {
    method: "POST",
    signal,
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({
      email: email.trim(),
      password,
      returnSecureToken: true,
    }),
  });
  if (
    !/^[a-zA-Z0-9_-]{1,128}$/.test(r.localId || "") ||
    !r.idToken ||
    r.mfaPendingCredential
  )
    throw new Fallo("No se pudo validar la sesión completa.");
  return { uid: r.localId, token: r.idToken };
}
async function leer({ uid, token }, tipo, signal) {
  const ruta = base + encodeURIComponent(uid) + "/" + tipo;
  const docs = new Map();
  let cursor = "";
  for (let i = 0; i < 100; i++) {
    const url = new URL(ruta);
    url.searchParams.set("pageSize", "200");
    for (const campo of campos[tipo])
      url.searchParams.append("mask.fieldPaths", campo);
    if (cursor) url.searchParams.set("pageToken", cursor);
    const pagina = await solicitar(url, {
      signal,
      headers: { Authorization: "Bearer " + token },
    });
    for (const d of pagina.documents ?? []) {
      const id = d.name.split("/").at(-1);
      const path = ruta.slice(ruta.indexOf("projects/"));
      if (
        !id ||
        d.name !== path + "/" + id ||
        d.fields?.promotorUid?.stringValue !== uid
      )
        throw new Fallo(
          "No se pudo verificar la autoría de todos los registros.",
        );
      const row = { id };
      for (const k of campos[tipo]) {
        const v = d.fields[k];
        if (v)
          row[k] =
            v.stringValue ??
            v.timestampValue ??
            (v.integerValue !== undefined
              ? Number(v.integerValue)
              : v.nullValue === null
                ? null
                : undefined);
      }
      docs.set(id, row);
    }
    if (!pagina.nextPageToken) return [...docs.values()];
    if (pagina.nextPageToken === cursor) break;
    cursor = pagina.nextPageToken;
  }
  throw new Fallo("Lectura incompleta. No se muestran totales parciales.");
}
export function colombia(ahora) {
  return new Date(ahora.getTime() - 18000000).toISOString().slice(0, 19);
}
export function resumir(evaluaciones, movimientos, ahora) {
  const corte = colombia(ahora);
  const visitas = new Map();
  let omitidos = 0;
  const registros = [];
  for (const e of evaluaciones) {
    const f = new Date(e.fecha);
    const color = ["verde", "amarillo", "rojo"].indexOf(e.color?.toLowerCase());
    if (typeof e.fecha !== "string" || !Number.isFinite(+f) || color < 0) {
      omitidos++;
      continue;
    }
    registros.push({ fecha: colombia(f).slice(0, 10), color });
  }
  for (const m of movimientos) {
    if (!m.ninoUuid) {
      omitidos++;
      continue;
    }
    if (!visitas.has(m.ninoUuid)) visitas.set(m.ninoUuid, []);
    visitas.get(m.ninoUuid).push(m);
  }
  const agenda = {
    vencidas: 0,
    hoy: 0,
    futuras: 0,
    realizadas: 0,
    intervenciones: 0,
    conflictos: 0,
  };
  for (const serie of visitas.values()) {
    serie.sort((a, b) => a.orden - b.orden);
    let anterior = null,
      proxima = null,
      realizadas = 0,
      intervenciones = 0;
    const completa = serie.every((m, i) => {
      if (m.orden !== i + 1 || m.anteriorUuid !== anterior) return false;
      const fecha = m.proxima;
      if (
        fecha !== null &&
        !(
          typeof fecha === "string" &&
          /^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(?:\.\d+)?$/.test(fecha) &&
          Number.isFinite(Date.parse(fecha + "Z"))
        )
      )
        return false;
      switch (m.accion) {
        case "programar":
          if (proxima || !fecha) return false;
          break;
        case "reprogramar":
          if (!proxima || !fecha) return false;
          break;
        case "intervenir":
          if (fecha !== proxima) return false;
          intervenciones++;
          break;
        case "completar":
        case "cancelar":
          if (!proxima || fecha !== null) return false;
          if (m.accion === "completar") realizadas++;
          break;
        default:
          return false;
      }
      proxima = fecha;
      anterior = m.id;
      return true;
    });
    if (!completa) {
      agenda.conflictos++;
      continue;
    }
    agenda.realizadas += realizadas;
    agenda.intervenciones += intervenciones;
    if (proxima)
      agenda[
        proxima.slice(0, 19) < corte
          ? "vencidas"
          : proxima.slice(0, 10) === corte.slice(0, 10)
            ? "hoy"
            : "futuras"
      ]++;
  }
  return { registros, agenda, omitidos, corte };
}
export async function consultar(sesion, signal) {
  const [e, m] = await Promise.all([
    leer(sesion, "evaluaciones", signal),
    leer(sesion, "seguimientos", signal),
  ]);
  return resumir(e, m, new Date());
}
