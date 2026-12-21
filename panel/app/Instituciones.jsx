import { useState, useRef, useEffect } from "react";
import {
  Building2,
  RefreshCw,
  MapPin,
  Plus,
  ArrowRight,
  UsersRound,
} from "lucide-react";
import mapa from "./territorio.json";
import {
  codigo,
  conexion,
  roles,
  indicadores,
  agregado,
} from "./instituciones.mjs";

function demora(inicio, fin) {
  const ms = Date.parse(fin) - Date.parse(inicio);
  if (!Number.isFinite(ms) || ms < 0) return "Sin confirmar";
  if (ms < 1000) return "menos de 1 s";
  const s = Math.floor(ms / 1000);
  return s < 60 ? s + " s" : Math.floor(s / 60) + " min " + (s % 60) + " s";
}

const municipios = Object.keys(mapa);
const fecha = (s) =>
  new Date(s).toLocaleString("es-CO", {
    timeZone: "America/Bogota",
    dateStyle: "short",
    timeStyle: "short",
  });
function muestra() {
  const brigadas = ["Maicao", "Uribia", "Manaure", "Riohacha"].map(
    (municipio, i) => ({
      nombre: "Brigada " + (i + 1),
      municipio,
      activa: true,
      id: codigo(),
    }),
  );
  const miembros = ["Ana", "Luis", "Sara", "Juan", "Rosa"].map((nombre, i) => ({
    nombre,
    id: "demo" + i,
    rol: "campo",
    estado: i === 4 ? "solicitud" : "activo",
    brigada: brigadas[i]?.id || "",
  }));
  const casos = Array.from({ length: 36 }, (_, i) => {
    const p = miembros[i % 4],
      t = Date.now() - (i + 1) * 3600000;
    return {
      id: "NG-" + (1001 + i),
      creado: new Date(t).toISOString(),
      recibido: i > 7 ? new Date(t + 60000 * (10 + i)).toISOString() : null,
      estado: i < 8 ? "asignado" : i < 21 ? "recibido" : "cerrado",
      municipio: brigadas[i % 4].municipio,
      receptor: p.id,
      brigada: p.brigada,
    };
  });
  const inst = {
    id: codigo(),
    nombre: "Red de práctica · La Guajira",
    clase: "Universidad",
  };
  return {
    inst,
    rol: "admin",
    brigadas,
    miembros,
    casos,
    informes: [],
    bitacora: [
      {
        id: codigo(),
        tipo: "acceso",
        actor: "demo",
        objetivo: inst.id,
        actualizado: new Date().toISOString(),
      },
    ],
  };
}
function Resumen({ casos }) {
  const [zona, setZona] = useState("");
  const num = indicadores(casos.filter((c) => !zona || c.municipio === zona));
  const cuenta = (m) =>
    casos.filter((c) => c.municipio === m && c.estado !== "cerrado").length;
  return (
    <div className="o-grid">
      <section>
        <h2>
          <MapPin />
          Casos abiertos por municipio
        </h2>
        <svg viewBox="10 10 410 335" aria-label="Municipios de La Guajira">
          {municipios.map((m) => (
            <path
              key={m}
              role="button"
              tabIndex={0}
              aria-label={m + ", " + cuenta(m) + " abiertos"}
              aria-pressed={zona === m}
              onClick={() => setZona(m)}
              onKeyDown={(e) => {
                if (["Enter", " "].includes(e.key)) {
                  e.preventDefault();
                  setZona(m);
                }
              }}
              d={mapa[m]}
              stroke="#fff"
              strokeWidth="1.2"
              fill={
                zona === m
                  ? "#dc833d"
                  : cuenta(m) > 4
                    ? "#09695e"
                    : cuenta(m)
                      ? "#65bcac"
                      : "#dde7e4"
              }
            >
              <title>
                {m} · {cuenta(m)} abiertos
              </title>
            </path>
          ))}
        </svg>
        <div className="o-row">
          {["0", "1–4", "5 o más", "Selección"].map((v, i) => (
            <span key={v}>
              <i
                style={{
                  background: ["#dde7e4", "#65bcac", "#09695e", "#dc833d"][i],
                }}
              />
              {v}
            </span>
          ))}
        </div>
        <small>
          Municipios adaptados de{" "}
          <a href="https://www.geoboundaries.org/api/current/gbOpen/COL/ADM2/">
            DANE / geoBoundaries
          </a>{" "}
          · <a href="https://creativecommons.org/licenses/by/4.0/">CC BY 4.0</a>
        </small>
      </section>
      <section>
        <h2>Resultados de gestión</h2>
        <label>
          Territorio
          <select value={zona} onChange={(e) => setZona(e.target.value)}>
            <option value="">Toda La Guajira</option>
            {municipios.map((m) => (
              <option key={m}>{m}</option>
            ))}
          </select>
        </label>
        <div className="o-stats">
          {[
            [num.total, "Casos asignados en total"],
            [num.abiertos, "En gestión"],
            [
              num.porcentaje === null ? "—" : num.porcentaje + "%",
              "Gestiones cerradas",
            ],
            [
              num.mediana === null
                ? "—"
                : num.mediana < 1
                  ? "< 1 min"
                  : Math.round(num.mediana) + " min",
              "Mediana hasta el acuse",
            ],
          ].map(([v, k]) => (
            <div key={k}>
              <strong>{v}</strong>
              {k}
            </div>
          ))}
        </div>
        <p>
          {num.cerrados} cierres de {num.total} asignaciones. Tiempo calculado
          desde la asignación inicial con {num.acuses} acuses. El cierre
          administrativo no acredita atención clínica.
        </p>
      </section>
    </div>
  );
}
export default function Instituciones({ sesion, ensayo = false }) {
  const [d, setD] = useState(() => (ensayo ? muestra() : null)),
    [tab, cambiar] = useState("Territorio"),
    [msg, avisar] = useState(""),
    [busy, esperar] = useState(false),
    [codigoOrg, setOrg] = useState("");
  const ref = useRef(null);
  useEffect(() => () => ref.current?.abort(), []);
  const org = d?.inst.id || codigoOrg.trim();
  async function actuar(tipo, id, datos, version) {
    if (busy) return;
    const control = new AbortController();
    ref.current = control;
    esperar(true);
    avisar("");
    let guardado = false;
    try {
      if (ensayo) {
        if (!tipo) return;
        const actualizado = new Date().toISOString();
        if (!version && d[tipo].some((x) => x.id === id))
          throw Error("Ya existe el registro.");
        const nuevo = {
          ...datos,
          id,
          version: codigo(),
          actualizado,
          ...(tipo === "casos" && !version ? { creado: actualizado } : {}),
        };
        setD({
          ...d,
          [tipo]: version
            ? d[tipo].map((x) => (x.id === id ? { ...x, ...nuevo } : x))
            : [nuevo, ...d[tipo]],
          bitacora: [
            { tipo, objetivo: id, id: codigo(), actor: "demo", actualizado },
            ...d.bitacora,
          ],
        });
        avisar("Cambio aplicado en el ensayo.");
        return;
      }
      const api = conexion(sesion, control.signal);
      const key = tipo === "institucion" ? id : org;
      if (tipo) {
        await api.guardar(key, tipo, id, datos, version);
        guardado = true;
      }
      setOrg(key);
      if (tipo === "miembros" && !version) {
        avisar("Solicitud enviada. Abre la institución cuando te aprueben.");
        return;
      }
      const resultado = await api.abrir(key);
      if (control.signal.aborted) return;
      setD(resultado);
      if (!d || d.rol !== resultado.rol)
        cambiar(
          resultado.rol === "investigacion"
            ? "Investigación"
            : resultado.rol === "campo"
              ? "Campo"
              : "Territorio",
        );
      avisar(tipo ? "Cambio confirmado." : "Información actualizada.");
    } catch (e) {
      if (!control.signal.aborted) {
        if (
          !ensayo &&
          (!tipo || guardado || e.message.includes("Acceso denegado"))
        )
          setD(null);
        avisar(
          guardado
            ? "Cambio confirmado. Vuelve a abrir con el código mostrado."
            : e.message,
        );
      }
    } finally {
      if (!control.signal.aborted) esperar(false);
    }
  }
  const enviar = (fn) => (e) => {
    e.preventDefault();
    fn(Object.fromEntries(new FormData(e.currentTarget)));
  };
  const nombre = (
    <label>
      Nombre
      <input
        name="nombre"
        required
        minLength={2}
        maxLength={80}
        pattern={".*\\S.*"}
      />
    </label>
  );
  const municipio = (
    <label>
      Municipio
      <select name="municipio">
        {municipios.map((m) => (
          <option key={m}>{m}</option>
        ))}
      </select>
    </label>
  );
  const admin = d?.rol === "admin",
    gestiona = admin || d?.rol === "coordinacion";
  const grupo = (id) => d.brigadas.find((g) => g.id === id);
  const disponibles = d?.miembros.filter(
    (m) =>
      m.estado === "activo" && m.rol === "campo" && grupo(m.brigada)?.activa,
  );
  const resumen = d && agregado(d.casos);
  function asignar({ id, receptor }, version) {
    const b = grupo(disponibles.find((p) => p.id === receptor).brigada);
    actuar(
      "casos",
      id,
      { receptor, brigada: b.id, municipio: b.municipio, estado: "asignado" },
      version,
    );
  }
  const receptor = (actual) => (
    <label>
      Responsable
      <select required name="receptor" defaultValue={actual || ""}>
        <option value="">Selecciona personal de campo</option>
        {disponibles.map((m) => (
          <option key={m.id} value={m.id}>
            {m.nombre} · {grupo(m.brigada).municipio} · {m.id.slice(-6)}
          </option>
        ))}
      </select>
    </label>
  );
  return (
    <div className="institucional">
      {ensayo && (
        <p className="o-info">
          Ensayo con datos ficticios · Los cambios se descartan al recargar. Sin
          conexión a Firebase ni a Android.
        </p>
      )}
      <div className="o-row">
        <div style={{ flex: 1 }}>
          <b>
            {d
              ? d.inst.clase + " · " + roles[d.rol]
              : "COORDINACIÓN TERRITORIAL"}
          </b>
          <h1>{d?.inst.nombre || "Instituciones"}</h1>
          {d && (
            <small>
              Código institucional · <code>{org}</code>
            </small>
          )}
        </div>
        {d && !ensayo && (
          <>
            <button disabled={busy} onClick={() => actuar()}>
              <RefreshCw size={16} />
              Actualizar
            </button>
            <button
              disabled={busy}
              onClick={() => {
                setD(null);
                avisar("");
                setOrg("");
              }}
            >
              Cambiar institución
            </button>
          </>
        )}
      </div>
      <p role="status">{busy ? "Consultando…" : msg}</p>
      <fieldset disabled={busy}>
        {!d ? (
          <div className="o-grid">
            <section>
              <h2>
                <Building2 />
                Acceder con código
              </h2>
              <p>
                La coordinación te facilita el código. El acceso requiere
                aprobación.
              </p>
              <label>
                Código institucional
                <input
                  value={codigoOrg}
                  onChange={(e) => setOrg(e.target.value)}
                  maxLength={32}
                />
              </label>
              <button type="button" onClick={() => actuar()}>
                Abrir institución <ArrowRight size={16} />
              </button>
              <h3>Solicitar ingreso por primera vez</h3>
              <form
                onSubmit={enviar(({ nombre }) =>
                  actuar("miembros", sesion.uid, {
                    nombre: nombre.trim(),
                    estado: "solicitud",
                    brigada: "",
                    rol: "campo",
                  }),
                )}
              >
                {nombre}
                <button>Enviar solicitud</button>
              </form>
            </section>
            <section>
              <h2>
                <Plus />
                Registrar organización
              </h2>
              <p>
                Crearás un espacio de piloto independiente y serás su
                administrador. Guarda el código para regresar. El registro no
                verifica la afiliación institucional.
              </p>
              <form
                onSubmit={enviar((datos) =>
                  actuar("institucion", codigo(), {
                    ...datos,
                    nombre: datos.nombre.trim(),
                  }),
                )}
              >
                {nombre}
                <label>
                  Tipo
                  <select name="clase">
                    {[
                      "Fundación",
                      "Universidad",
                      "IPS",
                      "Entidad territorial",
                      "Otra",
                    ].map((c) => (
                      <option key={c}>{c}</option>
                    ))}
                  </select>
                </label>
                <button>Crear institución</button>
              </form>
            </section>
          </div>
        ) : (
          <>
            <nav className="org-nav">
              {(gestiona
                ? [
                    "Territorio",
                    "Equipo",
                    "Brigadas",
                    "Asignaciones",
                    "Investigación",
                    ...(admin ? ["Auditoría"] : []),
                  ]
                : [tab]
              ).map((t) => (
                <button
                  key={t}
                  aria-pressed={t === tab}
                  onClick={() => {
                    cambiar(t);
                    avisar("");
                  }}
                >
                  {t}
                </button>
              ))}
            </nav>
            {tab === "Campo" && (
              <section>
                Usa el código institucional en Android, en Asignaciones de
                brigada. Solicita a la administración que te vincule a una
                brigada.
              </section>
            )}
            {gestiona && tab === "Territorio" && <Resumen casos={d.casos} />}
            {gestiona && tab === "Equipo" && (
              <section>
                <h2>
                  <UsersRound />
                  Solicitudes y miembros
                </h2>
                <p>
                  Verifica la identidad y el UID por otro canal antes de
                  aprobar. El nombre lo indica el solicitante. Solo
                  administración puede cambiar permisos.
                </p>
                {!d.miembros.length && "Aún no hay solicitudes."}
                {d.miembros.map((m) => (
                  <form
                    className="o-row"
                    key={m.id + m.estado + m.rol + m.brigada}
                    onSubmit={enviar((v) =>
                      actuar(
                        "miembros",
                        m.id,
                        {
                          ...v,
                          brigada:
                            v.rol === "campo" && v.estado === "activo"
                              ? v.brigada
                              : "",
                        },
                        m.version || "demo",
                      ),
                    )}
                  >
                    <div>
                      <strong>
                        {m.nombre} · {m.estado}
                      </strong>
                      <small>{m.id}</small>
                    </div>
                    {admin ? (
                      <>
                        <label>
                          Rol
                          <select name="rol" defaultValue={m.rol}>
                            {["campo", "coordinacion", "investigacion"].map(
                              (r) => (
                                <option key={r} value={r}>
                                  {roles[r]}
                                </option>
                              ),
                            )}
                          </select>
                        </label>
                        <label>
                          Brigada de campo
                          <select name="brigada" defaultValue={m.brigada}>
                            <option value="">Sin brigada</option>
                            {d.brigadas
                              .filter((b) => b.activa)
                              .map((b) => (
                                <option key={b.id} value={b.id}>
                                  {b.nombre} · {b.municipio}
                                </option>
                              ))}
                          </select>
                        </label>
                        <label>
                          Estado
                          <select
                            name="estado"
                            defaultValue={
                              m.estado === "suspendido"
                                ? "suspendido"
                                : "activo"
                            }
                          >
                            <option value="activo">Activo</option>
                            <option value="suspendido">Suspendido</option>
                          </select>
                        </label>
                        <button>
                          {m.estado === "solicitud"
                            ? "Resolver solicitud"
                            : "Guardar"}
                        </button>
                      </>
                    ) : (
                      roles[m.rol]
                    )}
                  </form>
                ))}
              </section>
            )}
            {gestiona && tab === "Brigadas" && (
              <section>
                <h2>Nueva brigada</h2>
                <form
                  className="o-row"
                  onSubmit={enviar((v) =>
                    actuar("brigadas", codigo(), {
                      ...v,
                      nombre: v.nombre.trim(),
                      activa: true,
                    }),
                  )}
                >
                  {nombre}
                  {municipio}
                  <button>Crear brigada</button>
                </form>
                {d.brigadas.map((g) => (
                  <div className="o-row" key={g.id}>
                    <strong>
                      {g.nombre} · {g.municipio}
                    </strong>
                    {g.activa ? "Activa" : "En pausa"}
                    <button
                      onClick={() =>
                        actuar(
                          "brigadas",
                          g.id,
                          { activa: !g.activa },
                          g.version || "demo",
                        )
                      }
                    >
                      {g.activa ? "Pausar asignaciones" : "Reactivar"}
                    </button>
                  </div>
                ))}
              </section>
            )}
            {gestiona && tab === "Asignaciones" && (
              <section>
                <h2>Asignar un caso</h2>
                <p>
                  Usa un código ficticio como NG-1234. Nunca uses documentos de
                  identidad. Android recibe el código y municipio al consultar
                  con conexión.
                </p>
                {disponibles.length ? (
                  <form className="o-row" onSubmit={enviar((v) => asignar(v))}>
                    <label>
                      Código de caso
                      <input
                        name="id"
                        required
                        pattern="NG-[0-9]{4,10}"
                        placeholder="NG-1234"
                      />
                    </label>
                    {receptor()}
                    <button>Asignar caso</button>
                  </form>
                ) : (
                  "Activa una brigada y vincula personal de campo en Equipo."
                )}
                {d.casos.map((c) => (
                  <div className="o-row" key={c.id}>
                    <strong>
                      {c.id} · {c.municipio}
                    </strong>
                    <span>
                      {d.miembros.find((p) => p.id === c.receptor)?.nombre} ·{" "}
                      {c.estado}
                    </span>
                    <small>Asignación · {fecha(c.creado)}</small>
                    {c.recibido && (
                      <small>Acuse en {demora(c.creado, c.recibido)}</small>
                    )}
                    {c.seguimientoEn && (
                      <strong>
                        {c.resultado} · {fecha(c.seguimientoEn)} · Seguimiento
                        en {demora(c.creado, c.seguimientoEn)} desde la
                        asignación
                      </strong>
                    )}
                    {c.controles?.length > 0 && (
                      <div>
                        <b>Seguimientos posteriores</b>
                        {c.controles.map((v, i) => (
                          <p key={v.id}>
                            Control {i + 2} · {v.resultado} ·{" "}
                            {fecha(v.actualizado)}
                          </p>
                        ))}
                      </div>
                    )}
                    {c.estado === "asignado" && !!disponibles.length && (
                      <details>
                        <summary>Reasignar</summary>
                        <form
                          onSubmit={enviar((v) =>
                            asignar({ ...v, id: c.id }, c.version || "demo"),
                          )}
                        >
                          {receptor(c.receptor)}
                          <button>Confirmar cambio</button>
                        </form>
                      </details>
                    )}
                  </div>
                ))}
              </section>
            )}
            {tab === "Investigación" && (
              <section>
                <h2>Informes agregados</h2>
                <p>
                  Totales institucionales redondeados hacia abajo a decenas.
                  Solo se publican si cada grupo alcanza 10 casos. Evalúa el
                  riesgo de identificación antes de compartir resultados.
                </p>
                {gestiona && (
                  <button
                    disabled={!resumen}
                    onClick={() => actuar("informes", codigo(), resumen)}
                  >
                    Publicar corte para investigación
                  </button>
                )}
                {!d.informes.length && <p>Sin cortes publicados.</p>}
                {d.informes.map((i) => (
                  <div className="o-row" key={i.id}>
                    {fecha(i.actualizado)}
                    <strong>
                      {i.abiertos} abiertos · {i.cerrados} cerrados
                    </strong>
                    <a
                      download="corte.csv"
                      href={
                        "data:text/csv;charset=utf-8," +
                        encodeURIComponent(
                          "abiertos,cerrados\n" +
                            i.abiertos +
                            "," +
                            i.cerrados +
                            "\n",
                        )
                      }
                    >
                      Descargar CSV
                    </a>
                  </div>
                ))}
              </section>
            )}
            {admin && tab === "Auditoría" && (
              <section>
                <h2>Accesos y modificaciones</h2>
                <p>
                  Aperturas registradas por la aplicación y cambios confirmados
                  · Hora de Colombia
                </p>
                {d.bitacora.map((e) => (
                  <div className="o-row" key={e.id}>
                    <strong>
                      {fecha(e.actualizado)} · {e.tipo}
                    </strong>
                    <span>Usuario · {e.actor}</span>
                    <small>Destino · {e.objetivo}</small>
                  </div>
                ))}
              </section>
            )}
          </>
        )}
      </fieldset>
    </div>
  );
}
