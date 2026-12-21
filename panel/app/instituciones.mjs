// Las reglas del proyecto validan cada lectura y el lote de escritura completo.
const raiz = "projects/nutrilaguajira/databases/(default)/documents";
const url = "https://firestore.googleapis.com/v1/" + raiz;
export const codigo = () => crypto.randomUUID().replaceAll("-", "");
export const roles = {
  coordinacion: "Coordinación",
  campo: "Personal de campo",
  investigacion: "Investigación",
  admin: "Administración",
};
const sello = (fieldPath) => ({ fieldPath, setToServerValue: "REQUEST_TIME" });
const valor = (v) =>
  typeof v === "boolean"
    ? { booleanValue: v }
    : typeof v === "number"
      ? { integerValue: String(v) }
      : { stringValue: v };
function documento(name, datos) {
  return {
    name,
    fields: Object.fromEntries(
      Object.entries(datos).map(([k, v]) => [k, valor(v)]),
    ),
  };
}
function leer(d) {
  const datos = Object.fromEntries(
    Object.entries(d.fields || {}).map(([k, v]) => [
      k,
      v.stringValue ??
        v.timestampValue ??
        v.booleanValue ??
        Number(v.integerValue),
    ]),
  );
  return { ...datos, id: d.name.split("/").at(-1), version: d.updateTime };
}
function validar(org) {
  if (!/^[a-f0-9]{32}$/.test(org))
    throw Error("Usa el código institucional de 32 caracteres.");
}
export function lote(uid, org, tipo, id, datos = {}, version) {
  validar(org);
  if (
    !/^[A-Za-z0-9_-]{1,128}$/.test(id) ||
    ![
      "institucion",
      "miembros",
      "brigadas",
      "casos",
      "informes",
      "acceso",
    ].includes(tipo)
  )
    throw Error("Código o acción inválida.");
  const evento = codigo(),
    ruta = raiz + "/instituciones/" + org;
  const writes = [];
  if (tipo !== "acceso") {
    const updateTransforms = [sello("actualizado")];
    if (tipo === "casos" && !version) updateTransforms.push(sello("creado"));
    writes.push({
      update: documento(
        tipo === "institucion" ? ruta : ruta + "/" + tipo + "/" + id,
        { ...datos, actor: uid, evento },
      ),
      updateTransforms,
      currentDocument: version ? { updateTime: version } : { exists: false },
      ...(version
        ? {
            updateMask: {
              fieldPaths: [...Object.keys(datos), "actor", "evento"],
            },
          }
        : {}),
    });
  }
  writes.push({
    update: documento(ruta + "/bitacora/" + evento, {
      actor: uid,
      tipo,
      objetivo: id,
    }),
    updateTransforms: [sello("actualizado")],
    currentDocument: { exists: false },
  });
  return { writes };
}
export function conexion({ uid, token }, signal) {
  async function pedir(path, body) {
    const r = await fetch(url + path, {
      method: body ? "POST" : "GET",
      headers: {
        Authorization: "Bearer " + token,
        ...(body ? { "Content-Type": "application/json" } : {}),
      },
      body: body ? JSON.stringify(body) : undefined,
      cache: "no-store",
      credentials: "omit",
      redirect: "error",
      referrerPolicy: "no-referrer",
      signal,
    });
    if (!r.ok)
      throw Error(
        {
          401: "La sesión venció. Vuelve a ingresar.",
          403: "Acceso denegado. Comprueba tu rol, el código y la activación de las reglas institucionales.",
          404: "No se encontró la institución.",
          409: "Ya existe el registro o hay cambios más recientes. Actualiza antes de reintentar.",
          400: "No se pudo confirmar el cambio. Actualiza la información.",
        }[r.status] || "Firebase no confirmó la operación.",
      );
    return r.json();
  }
  const guardar = (org, tipo, id, datos, version) =>
    pedir(":commit", lote(uid, org, tipo, id, datos, version));
  async function abrir(org) {
    validar(org);
    const ruta = "/instituciones/" + org;
    const inst = leer(await pedir(ruta));
    const rol =
      inst.actor === uid
        ? "admin"
        : leer(await pedir(ruta + "/miembros/" + uid)).rol;
    await guardar(org, "acceso", org);
    async function lista(tipo) {
      const rows = [];
      let cursor = "";
      do {
        const pagina = await pedir(
          ruta +
            "/" +
            tipo +
            "?pageSize=200&pageToken=" +
            encodeURIComponent(cursor),
        );
        rows.push(...(pagina.documents || []).map(leer));
        cursor = pagina.nextPageToken;
      } while (cursor);
      return rows.sort((a, b) => b.actualizado.localeCompare(a.actualizado));
    }
    const gestion = ["admin", "coordinacion"].includes(rol);
    const [miembros, brigadas, casos, informes, bitacora, controles] =
      await Promise.all([
        gestion ? lista("miembros") : [],
        gestion ? lista("brigadas") : [],
        gestion ? lista("casos") : [],
        rol !== "campo" ? lista("informes") : [],
        rol === "admin" ? lista("bitacora") : [],
        gestion ? lista("controles") : [],
      ]);
    const porCaso = new Map();
    for (const item of controles) {
      if (!porCaso.has(item.caso)) porCaso.set(item.caso, []);
      porCaso.get(item.caso).push(item);
    }
    for (const c of casos) c.controles = (porCaso.get(c.id) || []).reverse();
    return { inst, rol, miembros, brigadas, casos, informes, bitacora };
  }
  return { abrir, guardar };
}
export function indicadores(casos) {
  const total = casos.length,
    cerrados = casos.filter((c) => c.estado === "cerrado").length;
  const minutos = casos
    .filter((c) => c.recibido)
    .map((c) => (Date.parse(c.recibido) - Date.parse(c.creado)) / 60000)
    .filter((n) => Number.isFinite(n) && n >= 0)
    .sort((a, b) => a - b);
  const n = minutos.length;
  const mediana = n
    ? (minutos[Math.floor((n - 1) / 2)] + minutos[Math.floor(n / 2)]) / 2
    : null;
  return {
    total,
    cerrados,
    abiertos: total - cerrados,
    acuses: n,
    mediana,
    porcentaje: total ? Math.round((cerrados / total) * 100) : null,
  };
}
export function agregado(casos) {
  const { abiertos, cerrados } = indicadores(casos);
  if (Math.min(abiertos, cerrados) < 10) return null;
  return {
    abiertos: 10 * Math.floor(abiertos / 10),
    cerrados: 10 * Math.floor(cerrados / 10),
  };
}
