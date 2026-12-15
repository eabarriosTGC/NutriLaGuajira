"use client";
import Instituciones from "./Instituciones";
import { entrar, consultar, Fallo } from "./firebase.mjs";
import { LogOut, RefreshCw, LockKeyhole, CloudCheck } from "lucide-react";
import { useState, useEffect, useRef } from "react";
import {
  LayoutDashboard,
  UsersRound,
  CalendarDays,
  ArrowRightLeft,
  MapPin,
  FileChartColumn,
  ChevronRight,
  ChevronDown,
  Menu,
  X,
  Download,
  ClipboardCheck,
  CalendarClock,
  Clock3,
  Bell,
  Search,
  ArrowRight,
  Building2,
  RotateCcw,
  Check,
  FlaskConical,
  ShieldCheck,
  UserRoundCheck,
  CalendarCheck,
  ChevronLeft,
} from "lucide-react";
import {
  personal,
  brigadas,
  municipios,
  estados,
  datos,
  hoy,
  fecha,
  estado,
  cambiar,
  seleccionar,
  resumen,
} from "./model.mjs";

const tabs = [
  "Resumen",
  "Casos",
  "Agenda",
  "Remisiones",
  "Brigadas",
  "Reportes",
];
const icons = [
  LayoutDashboard,
  UsersRound,
  CalendarDays,
  ArrowRightLeft,
  UserRoundCheck,
  FileChartColumn,
];
const tones = ["#158675", "#f2b04a", "#dc6054"];
const localKey = "nutri-panel-demo-1";
const date = (f) =>
  new Date(f + "T12:00:00Z")
    .toLocaleDateString("es-CO", {
      day: "numeric",
      month: "short",
      timeZone: "UTC",
    })
    .replace(".", "");
function Logo() {
  return (
    <div className="logo">
      <svg width="42" height="46" viewBox="0 0 44 46" aria-hidden>
        <path d="M22 1 43 23 22 45 1 23Z" fill="#087368" />
        <path d="M22 8 36 23 22 38 8 23Z" fill="#ffcb73" />
        <path d="M22 14 30 23 22 32 14 23Z" fill="#b34b2d" />
        <path d="M22 19 26 23 22 27 18 23Z" fill="white" />
      </svg>
      <div>
        Nutri<span>LaGuajira</span>
        <small>Panel institucional</small>
      </div>
    </div>
  );
}
function Paisaje() {
  return (
    <svg
      preserveAspectRatio="xMidYMax slice"
      viewBox="0 0 240 150"
      className="paisaje"
      aria-hidden
    >
      <circle cx="164" cy="67" r="32" fill="#f9cb7b" />
      <path d="M0 68 Q40 59 100 88 T240 78V150H0" fill="#f6deb3" />
      <path d="M0 106 Q65 105 129 88 T240 80V150H0" fill="#e5a06c" />
      <path d="M0 93 Q43 78 133 116 T240 103V150H0" fill="#bf7047" />
      <path d="M0 126 Q98 113 166 107 T240 123V150H0" fill="#377f70" />
      <path
        d="M44 125V53m0 34Q26 87 26 72V61m18 12Q60 73 60 63V43M87 126V86m0 19Q75 105 75 96v-6"
        fill="none"
        stroke="#165e54"
        strokeLinecap="round"
        strokeWidth="7"
      />
      <path d="M0 114Q86 122 140 130T240 115V150H0" fill="#12564f" />
      <path
        d="M113 32l6 3 6-5m-22 14 5 2 4-4"
        fill="none"
        stroke="#875438"
        strokeWidth="1.6"
      />
    </svg>
  );
}
function Select({ icon: Icon, children, ...props }) {
  return (
    <label className="select">
      <Icon size={17} />
      <select {...props}>{children}</select>
      <ChevronDown size={15} />
    </label>
  );
}
function Chart({ rows, fin, dias }) {
  const [hover, setHover] = useState(null);
  const group = dias === 90 ? 3 : 1;
  const points = Array.from({ length: dias / group }, (_, i) => {
    const f = fecha(fin, 1 - dias + i * group),
      end = fecha(f, group - 1);
    return {
      label: date(f) + (group === 1 ? "" : " – " + date(end)),
      n: rows.filter((r) => r.fecha >= f && r.fecha <= end).length,
    };
  });
  const max = Math.max(
    4,
    Math.ceil(Math.max(...points.map((p) => p.n)) / 4) * 4,
  );
  const x = (i) => (i * 560) / (points.length - 1),
    y = (i) => 172 * (1 - points[i].n / max);
  const path = points.reduce(
    (d, p, i) =>
      i
        ? d +
          " C" +
          (x(i - 1) + x(i)) / 2 +
          " " +
          y(i - 1) +
          " " +
          (x(i - 1) + x(i)) / 2 +
          " " +
          y(i) +
          " " +
          x(i) +
          " " +
          y(i)
        : "M0 " + y(0),
    "",
  );
  const i = Math.min(hover ?? points.length - 1, points.length - 1);
  return (
    <article className="panel chart">
      <div className="heading">
        <h2>Actividad de tamizaje</h2>
        <span className="legend">
          <i />
          Cada {group === 1 ? "día" : "3 días"}
        </span>
      </div>
      <div
        className="plot"
        tabIndex={0}
        role="slider"
        aria-label="Tamizajes por periodo"
        aria-valuemin={1}
        aria-valuemax={points.length}
        aria-valuenow={i + 1}
        aria-valuetext={points[i].label + " · " + points[i].n}
        onKeyDown={(e) => {
          if (e.key === "ArrowLeft" || e.key === "ArrowRight")
            setHover(
              Math.max(
                0,
                Math.min(
                  points.length - 1,
                  i + (e.key === "ArrowLeft" ? -1 : 1),
                ),
              ),
            );
        }}
        onPointerMove={(e) => {
          const r = e.currentTarget.getBoundingClientRect();
          setHover(
            Math.max(
              0,
              Math.round(
                ((e.clientX - r.left) / r.width) * (points.length - 1),
              ),
            ),
          );
        }}
        onPointerLeave={() => setHover(null)}
      >
        {[0, 1, 2, 3, 4].map((k) => (
          <div className="gridline" key={k} style={{ top: k * 25 + "%" }}>
            <span>{max - (k * max) / 4}</span>
          </div>
        ))}
        <svg
          viewBox="0 0 560 172"
          preserveAspectRatio="none"
          width="100%"
          height="100%"
        >
          <defs>
            <linearGradient id="wash" x2="0" y2="1">
              <stop stopColor="#0c9c89" stopOpacity=".25" />
              <stop offset="1" stopColor="#0c9c89" stopOpacity=".015" />
            </linearGradient>
          </defs>
          <path d={path + " V172 H0Z"} fill="url(#wash)" />
          <path
            d={path}
            fill="none"
            stroke="#088473"
            strokeWidth="3"
            vectorEffect="non-scaling-stroke"
          />
        </svg>
        {points.map((p, j) =>
          j % Math.ceil((points.length - 1) / 5) === 0 ||
          j === points.length - 1 ? (
            <small key={j} style={{ left: x(j) / 5.6 + "%" }}>
              {date(fecha(fin, 1 - dias + j * group))}
            </small>
          ) : null,
        )}
        <div
          className="pin"
          style={{ left: x(i) / 5.6 + "%", top: y(i) / 1.72 + "%" }}
        >
          {hover !== null && (
            <b style={{ right: i > points.length * 0.65 ? 0 : "auto" }}>
              {points[i].label} · {points[i].n}
            </b>
          )}
        </div>
      </div>
    </article>
  );
}
function Donut({ total, values, go }) {
  let cursor = 0;
  return (
    <article className="panel">
      <h2>Semáforo nutricional</h2>
      <div className="donutbox">
        <div className="donut">
          <svg viewBox="0 0 120 120" aria-hidden>
            {values.map((n, i) => {
              const size = total ? (100 * n) / total : 0;
              const start = cursor;
              cursor += size;
              return (
                <circle
                  key={i}
                  cx="60"
                  cy="60"
                  r="51"
                  pathLength="100"
                  fill="none"
                  stroke={tones[i]}
                  strokeWidth="15"
                  strokeDasharray={Math.max(0, size - 0.65) + " 100"}
                  strokeDashoffset={-start}
                  transform="rotate(-90 60 60)"
                />
              );
            })}
          </svg>
          <div>
            <strong>{total}</strong>
            <small>Tamizajes</small>
          </div>
        </div>
        <div className="keys">
          {values.map((n, i) => (
            <button key={i} disabled={!go} onClick={() => go?.(1, estados[i])}>
              <i style={{ background: tones[i] }} />
              {estados[i]}
              <b>{n}</b>
              <span>{total ? Math.round((n * 100) / total) : 0}%</span>
            </button>
          ))}
        </div>
      </div>
    </article>
  );
}
function exportar(rows, fin) {
  const lines = [
    [
      "Municipio",
      "Tamizajes",
      "Verde",
      "Amarillo",
      "Rojo",
      "Visitas abiertas",
      "Vencidas",
      "Remisiones pendientes",
    ],
  ];
  for (const m of municipios) {
    const subset = rows.filter((r) => r.municipio === m);
    if (!subset.length) continue;
    const a = resumen(subset, fin);
    lines.push([
      m,
      subset.length,
      ...a.porColor,
      a.abiertas.length,
      a.vencidas.length,
      a.remisiones.length,
    ]);
  }
  const link = document.createElement("a");
  link.href = URL.createObjectURL(
    new Blob(["\ufeff" + lines.map((l) => l.join(";")).join("\r\n")], {
      type: "text/csv;charset=utf-8",
    }),
  );
  link.download = "NutriLaGuajira-demo-" + fin + ".csv";
  link.click();
  setTimeout(() => URL.revokeObjectURL(link.href), 500);
}
function Caso({ row: r, fin, editar, cerrar }) {
  const ref = useRef();
  const [cita, setCita] = useState(r.cita >= fin ? r.cita : fin);
  const [nota, setNota] = useState("Contacto telefónico");
  useEffect(() => {
    const d = ref.current;
    d.showModal();
    return () => d.close();
  }, []);
  return (
    <dialog
      ref={ref}
      onCancel={cerrar}
      onClick={(e) => {
        if (e.target === ref.current) cerrar();
      }}
      aria-label={"Caso " + r.id}
    >
      <section>
        <div className="heading">
          <h2>Caso {r.id}</h2>
          <button onClick={cerrar} aria-label="Cerrar">
            <X />
          </button>
        </div>
        <p>
          {r.municipio} · Tamizaje del {date(r.fecha)} · {estados[r.color]}
        </p>
        <label>
          Responsable
          <select
            value={r.persona}
            onChange={(e) => editar("Responsable", Number(e.target.value))}
          >
            {personal.map((p, i) => (
              <option key={p} value={i}>
                {p} · {brigadas[i % 3]}
              </option>
            ))}
          </select>
        </label>
        <h3>
          Visita · {estado(r, fin)} {r.cita && " · " + date(r.cita)}
        </h3>
        <form
          onSubmit={(e) => {
            e.preventDefault();
            editar("Visita", cita);
          }}
        >
          <input
            required
            aria-label="Fecha de visita"
            type="date"
            min={fin}
            value={cita}
            onChange={(e) => setCita(e.target.value)}
          />
          <button className="primary">
            {r.cita && !r.cerrada ? "Reprogramar" : "Programar"}
          </button>
        </form>
        {r.cita && !r.cerrada && r.cita <= fin && (
          <button className="link" onClick={() => editar("Visita realizada")}>
            <CalendarCheck />
            Marcar como realizada
          </button>
        )}
        <h3>Registrar intervención</h3>
        <form
          onSubmit={(e) => {
            e.preventDefault();
            editar("Intervención", nota);
          }}
        >
          <select
            aria-label="Intervención"
            value={nota}
            onChange={(e) => setNota(e.target.value)}
          >
            {[
              "Contacto telefónico",
              "Orientación familiar",
              "Visita domiciliaria",
            ].map((n) => (
              <option key={n}>{n}</option>
            ))}
          </select>
          <button className="primary">Registrar</button>
        </form>
        {r.remision && (
          <>
            <h3>Remisión · {r.remision}</h3>
            {r.remision === "Pendiente" && (
              <button
                className="link"
                onClick={() => editar("Acuse registrado")}
              >
                <Check />
                Confirmar recepción
              </button>
            )}
            <small>El acuse solo confirma la recepción.</small>
          </>
        )}
        <h3>Historial del caso</h3>
        {r.historial.map((a, i) => (
          <p key={i}>
            {date(a.fecha)} · {a.nota}
          </p>
        ))}
        <p>{date(r.fecha)} · Tamizaje registrado</p>
        <small>
          Simulación local · Los cambios solo se guardan en este navegador.
        </small>
      </section>
    </dialog>
  );
}
export default function Page() {
  return process.env.NEXT_PUBLIC_NUTRI_KEY ? <Privado /> : <Demo />;
}
function Demo() {
  const [base, setBase] = useState(null),
    [tab, setTab] = useState(0),
    [dias, setDias] = useState(30),
    [mun, setMun] = useState(""),
    [query, setQuery] = useState(""),
    [filtro, setFiltro] = useState(""),
    [pagina, setPagina] = useState(0),
    [activo, setActivo] = useState(null),
    [menu, setMenu] = useState(false),
    [aviso, setAviso] = useState("");
  useEffect(() => {
    const fin = hoy();
    let patches = {};
    try {
      const stored = JSON.parse(localStorage.getItem(localKey));
      if (stored?.fin === fin) patches = stored.patches || {};
    } catch {}
    setBase({ fin, patches, original: datos(fin) });
  }, []);
  if (!base)
    return (
      <main className="loading">
        <Logo />
      </main>
    );
  const { fin, patches, original } = base;
  const rows = seleccionar(
    original.map((r) => patches[r.id] || r),
    fin,
    dias,
    mun,
  );
  const { porColor, abiertas, vencidas, remisiones } = resumen(rows, fin);
  const go = (t, f = "") => {
    setTab(t);
    setFiltro(f);
    setPagina(0);
    setQuery("");
    setMenu(false);
    window.scrollTo(0, 0);
  };
  const save = (p) => {
    setBase({ ...base, patches: p });
    try {
      localStorage.setItem(localKey, JSON.stringify({ fin, patches: p }));
    } catch {
      setAviso("El navegador no permite conservar los cambios al recargar.");
    }
  };
  const focus = rows.find((r) => r.id === activo);
  const options =
    tab === 1
      ? estados
      : tab === 2
        ? ["Hoy", "Vencida", "Programada", "Realizada"]
        : tab === 3
          ? ["Pendiente", "Recibida"]
          : brigadas;
  const orden = (a, b) => a.cita.localeCompare(b.cita) || b.color - a.color;
  const list =
    tab === 0
      ? [...abiertas]
          .sort((a, b) => b.color - a.color || orden(a, b))
          .slice(0, 5)
      : rows
          .filter((r) => (tab === 2 ? r.cita : tab === 3 ? r.remision : true))
          .filter(
            (r) =>
              !filtro ||
              (tab === 2 && filtro === "Abiertas" && !r.cerrada) ||
              filtro ===
                (tab === 1
                  ? estados[r.color]
                  : tab === 2
                    ? estado(r, fin)
                    : tab === 3
                      ? r.remision
                      : brigadas[r.persona % 3]),
          )
          .filter((r) =>
            [r.id, r.municipio, personal[r.persona], brigadas[r.persona % 3]]
              .join(" ")
              .toLowerCase()
              .includes(query.trim().toLowerCase()),
          )
          .sort(tab === 2 ? orden : (a, b) => b.fecha.localeCompare(a.fecha));
  const last = Math.max(0, Math.ceil(list.length / 10) - 1),
    page = Math.min(pagina, last);
  const metrics = [
    ["Tamizajes", rows.length, ClipboardCheck, 1, "", "Registros del periodo"],
    [
      "Visitas pendientes",
      abiertas.length,
      CalendarClock,
      2,
      "",
      abiertas.filter((r) => r.cita === fin).length + " para hoy",
    ],
    [
      "Visitas vencidas",
      vencidas.length,
      Clock3,
      2,
      "Vencida",
      "Requieren seguimiento",
    ],
    [
      "Remisiones pendientes",
      remisiones.length,
      ArrowRightLeft,
      3,
      "Pendiente",
      "Sin acuse de recibo",
    ],
  ];
  return (
    <>
      <header>
        <button
          className="mobile"
          aria-label="Abrir menú"
          onClick={() => setMenu(true)}
        >
          <Menu />
        </button>
        <div className="mobile wordmark">NutriLaGuajira</div>
        <div className="crumb">
          <Building2 size={18} />
          Institucional <ChevronRight size={15} />
          <b>{tabs[tab]}</b>
        </div>
        <div className="right">
          <span className="demo">
            <FlaskConical size={14} />
            <span>Datos de prueba</span>
            <strong>Demo</strong>
          </span>
          <button
            aria-label="Ver visitas vencidas"
            className="bell"
            onClick={() => go(2, "Vencida")}
          >
            <Bell size={20} />
            {vencidas.length > 0 && <i />}
          </button>
          <div className="avatar">AC</div>
          <div className="profile">
            <b>Ana Castro</b>
            <small>Coordinación</small>
          </div>
        </div>
      </header>
      {menu && (
        <button
          aria-label="Cerrar menú"
          className="shade"
          onClick={() => setMenu(false)}
        />
      )}
      <aside className={menu ? "open" : ""}>
        <Logo />
        <nav>
          {tabs.map((t, i) => {
            const Icon = icons[i];
            return (
              <div key={t}>
                {(i === 0 || i === 4) && (
                  <small>{i ? "Gestión" : "Principal"}</small>
                )}
                <button
                  aria-current={tab === i ? "page" : undefined}
                  onClick={() => go(i)}
                >
                  <Icon size={19} />
                  {t}
                  {i === 3 && <b>{remisiones.length}</b>}
                </button>
              </div>
            );
          })}
        </nav>
        <button
          className="reset"
          onClick={() => {
            if (
              confirm("¿Restablecer los datos de prueba de este navegador?")
            ) {
              save({});
              setMun("");
              setDias(30);
              go(0);
            }
          }}
        >
          <RotateCcw size={16} />
          Reiniciar demo
        </button>
        <Paisaje />
      </aside>
      <main>
        <div className="intro">
          <div>
            <h1>{tab ? tabs[tab] : "Resumen territorial"}</h1>
            <p>
              {tab === 0
                ? "Seguimiento nutricional comunitario en La Guajira"
                : "Tamizajes del " +
                  date(fecha(fin, 1 - dias)) +
                  " al " +
                  date(fin) +
                  " · " +
                  fin.slice(0, 4)}
            </p>
          </div>
          <div className="filters">
            <Select
              icon={MapPin}
              aria-label="Municipio"
              value={mun}
              onChange={(e) => {
                setMun(e.target.value);
                setPagina(0);
              }}
            >
              <option value="">Todos los municipios</option>
              {municipios.map((m) => (
                <option key={m}>{m}</option>
              ))}
            </Select>
            <Select
              icon={CalendarDays}
              aria-label="Periodo de tamizaje"
              value={dias}
              onChange={(e) => {
                setDias(+e.target.value);
                setPagina(0);
              }}
            >
              {[7, 30, 90].map((n) => (
                <option key={n} value={n}>
                  Últimos {n} días
                </option>
              ))}
            </Select>
          </div>
        </div>
        {aviso && <p role="alert">{aviso}</p>}
        {(tab === 0 || tab === 5) && (
          <div className="stats">
            {metrics.map(([label, n, Icon, t, f, sub], i) => (
              <button
                key={label}
                className={"stat s" + i}
                onClick={() => {
                  go(t, f);
                  if (i === 1) setFiltro("Abiertas");
                }}
              >
                <span className="tile">
                  <Icon size={21} />
                </span>
                <span>{label}</span>
                <strong>{n}</strong>
                <small>{sub}</small>
              </button>
            ))}
          </div>
        )}
        {tab === 0 && (
          <div className="charts">
            <Chart rows={rows} fin={fin} dias={dias} />
            <Donut total={rows.length} values={porColor} go={go} />
          </div>
        )}
        {tab === 4 && (
          <div className="teams">
            {brigadas.map((b, i) => (
              <button className="panel" key={b} onClick={() => go(4, b)}>
                <h2>{b}</h2>
                <p>
                  {personal[i]} · {personal[i + 3]}
                </p>
                <b>
                  {abiertas.filter((r) => r.persona % 3 === i).length} visitas
                  abiertas
                </b>
              </button>
            ))}
          </div>
        )}
        {tab === 5 ? (
          <article className="panel">
            <div className="heading">
              <h2>Informe por municipio</h2>
              <button className="primary" onClick={() => exportar(rows, fin)}>
                <Download size={17} />
                Descargar CSV
              </button>
            </div>
            <p>
              Datos simulados y agrupados por municipio. El archivo incluye el
              semáforo, las visitas y las remisiones pendientes.
            </p>
            {municipios
              .filter((m) => !mun || mun === m)
              .map((m) => (
                <div key={m} className="report">
                  <b>{m}</b>
                  <span>
                    {rows.filter((r) => r.municipio === m).length} tamizajes
                  </span>
                </div>
              ))}
          </article>
        ) : (
          <article className="panel table">
            <div className="heading">
              <h2>
                {
                  [
                    "Seguimientos prioritarios",
                    "Listado de casos",
                    "Visitas por fecha",
                    "Bandeja de remisiones",
                    "Casos asignados",
                  ][tab]
                }
              </h2>
              {tab === 0 ? (
                <button className="link" onClick={() => go(2, "Abiertas")}>
                  Ver agenda <ArrowRight size={16} />
                </button>
              ) : (
                <div className="filters">
                  <label className="search">
                    <Search size={17} />
                    <input
                      type="search"
                      aria-label="Buscar"
                      placeholder="Código, municipio o persona"
                      value={query}
                      onChange={(e) => {
                        setQuery(e.target.value);
                        setPagina(0);
                      }}
                    />
                  </label>
                  <Select
                    icon={filtro ? Check : LayoutDashboard}
                    aria-label="Filtrar"
                    value={filtro}
                    onChange={(e) => {
                      setFiltro(e.target.value);
                      setPagina(0);
                    }}
                  >
                    <option value="">Todos</option>
                    {(tab === 2 ? ["Abiertas", ...options] : options).map(
                      (o) => (
                        <option key={o}>{o}</option>
                      ),
                    )}
                  </Select>
                </div>
              )}
            </div>
            <div className="scroll">
              <table>
                <thead>
                  <tr>
                    {[
                      "Caso",
                      "Municipio",
                      "Semáforo",
                      "Responsable",
                      tab === 3 || tab === 1 ? "Tamizaje" : "Visita",
                      tab === 3 ? "Remisión" : "Estado",
                      "",
                    ].map((t) => (
                      <th key={t}>{t}</th>
                    ))}
                  </tr>
                </thead>
                <tbody>
                  {list.slice(page * 10, page * 10 + 10).map((r) => (
                    <tr key={r.id} onClick={() => setActivo(r.id)}>
                      <td>
                        <button>{r.id}</button>
                      </td>
                      <td>{r.municipio}</td>
                      <td>
                        <span className={"chip c" + r.color}>
                          <i />
                          {estados[r.color]}
                        </span>
                      </td>
                      <td>
                        <em>
                          {personal[r.persona]
                            .split(" ")
                            .map((w) => w[0])
                            .join("")}
                        </em>
                        {personal[r.persona]}
                      </td>
                      <td>
                        {tab === 3 || tab === 1
                          ? date(r.fecha)
                          : r.cita
                            ? date(r.cita)
                            : "—"}
                      </td>
                      <td
                        className={
                          tab !== 3 && estado(r, fin) === "Vencida"
                            ? "late"
                            : ""
                        }
                      >
                        {tab === 3 ? r.remision : estado(r, fin)}
                      </td>
                      <td>
                        <ChevronRight size={17} />
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
            {!list.length && (
              <p className="empty">No hay resultados para estos filtros.</p>
            )}
            {tab !== 0 && (
              <div className="pages">
                {list.length} resultados{" "}
                <button
                  aria-label="Anterior"
                  disabled={!page}
                  onClick={() => setPagina(page - 1)}
                >
                  <ChevronLeft />
                </button>
                {page + 1} / {last + 1}
                <button
                  aria-label="Siguiente"
                  disabled={page === last}
                  onClick={() => setPagina(page + 1)}
                >
                  <ChevronRight />
                </button>
              </div>
            )}
          </article>
        )}
        <footer>
          <ShieldCheck size={15} /> Demostración con datos ficticios · Cambios
          locales durante el día · Hora de Colombia
        </footer>
      </main>
      {focus && (
        <Caso
          row={focus}
          fin={fin}
          cerrar={() => setActivo(null)}
          editar={(accion, valor) =>
            save({ ...patches, [focus.id]: cambiar(focus, accion, valor, fin) })
          }
        />
      )}
    </>
  );
}
function Privado() {
  const [ensayo, setEnsayo] = useState(false);
  useEffect(() => setEnsayo(new URLSearchParams(location.search).get("ensayo") === "1"), []);
  const [orgMode, setOrgMode] = useState(false);
  const [res, setRes] = useState(null),
    [error, setError] = useState(""),
    [cargando, setCargando] = useState(false),
    [dias, setDias] = useState(30);
  const session = useRef(null),
    pending = useRef(null),
    timer = useRef(null);
  function salir(msg = "") {
    pending.current?.abort();
    pending.current = null;
    clearTimeout(timer.current);
    session.current = null;
    setOrgMode(false);
    setRes(null);
    setError(msg);
    setCargando(false);
    setDias(30);
  }
  useEffect(() => {
    const ocultar = () => salir();
    window.addEventListener("pagehide", ocultar);
    return () => {
      window.removeEventListener("pagehide", ocultar);
      clearTimeout(timer.current);
      pending.current?.abort();
    };
  }, []);
  async function cargar(event) {
    event?.preventDefault();
    if (pending.current) return;
    const controller = new AbortController();
    pending.current = controller;
    const { signal } = controller;
    const timeout = setTimeout(() => controller.abort(), 45000);
    setError("");
    setCargando(true);
    try {
      if (event) {
        const form = event.currentTarget;
        const email = form.elements.correo.value,
          clave = form.elements.clave.value;
        form.elements.clave.value = "";
        const identidad = await entrar(
          process.env.NEXT_PUBLIC_NUTRI_KEY,
          email,
          clave,
          signal,
        );
        if (signal.aborted) throw Error();
        session.current = identidad;
        timer.current = setTimeout(
          () => salir("La sesión de consulta terminó. Vuelve a ingresar."),
          15 * 60000,
        );
      }
      const datos = await consultar(session.current, signal);
      if (!signal.aborted) setRes(datos);
      else throw Error();
    } catch (e) {
      if (pending.current === controller)
        salir(
          e instanceof Fallo
            ? e.message
            : "No se pudo completar la consulta. Revisa la conexión y vuelve a ingresar.",
        );
    } finally {
      clearTimeout(timeout);
      if (pending.current === controller) {
        pending.current = null;
        setCargando(false);
      }
    }
  }
  if (ensayo) return <main className="privado">
    <div className="barra"><Logo /><a href="/">Salir del ensayo</a></div>
    <Instituciones ensayo />
  </main>;
  if (!res)
    return (
      <main className="acceso">
        <section className="panel">
          <Logo />
          <div className="contenido">
            <span className="seguro">
              <LockKeyhole size={15} />
              Acceso privado
            </span>
            <h1>Consulta tu respaldo</h1>
            <p>
              Usa la misma cuenta de NutriLaGuajira que utilizas en el teléfono.
            </p>
            <form onSubmit={cargar}>
              <label>
                Correo electrónico
                <input
                  type="email"
                  name="correo"
                  autoComplete="username"
                  required
                  placeholder="nombre@institucion.edu.co"
                />
              </label>
              <label>
                Contraseña
                <input
                  type="password"
                  name="clave"
                  autoComplete="current-password"
                  required
                  placeholder="Tu contraseña"
                />
              </label>
              {error && (
                <p className="late" role="alert">
                  {error}
                </p>
              )}
              <button className="primary" disabled={cargando}>
                {cargando ? "Consultando Firebase…" : "Consultar mi cuenta"}
                <ArrowRight size={18} />
              </button>
            </form>
            <small>
              Seguimiento personal de solo lectura. La sesión se cierra a los 15 minutos. Las cuentas
              demo del teléfono funcionan únicamente en la app.
              <br /><a href="/?ensayo=1">Ensayar la gestión institucional con datos ficticios</a>
            </small>
          </div>
          <Paisaje />
        </section>
      </main>
    );
  const { agenda, registros, corte, omitidos } = res;
  const fin = corte.slice(0, 10),
    desde = fecha(fin, 1 - dias);
  const rows = registros.filter((r) => r.fecha >= desde && r.fecha <= fin);
  const valores = estados.map(
    (_, i) => rows.filter((r) => r.color === i).length,
  );
  const metrics = [
    ["Tamizajes", rows.length, ClipboardCheck, "Últimos " + dias + " días"],
    [
      "Visitas abiertas",
      agenda.hoy + agenda.futuras + agenda.vencidas,
      CalendarClock,
      "Toda la agenda",
    ],
    ["Visitas vencidas", agenda.vencidas, Clock3, "Incluidas en abiertas"],
    [
      "Intervenciones",
      agenda.intervenciones,
      UserRoundCheck,
      "Historial completo",
    ],
  ];
  return (
    <main className="privado">
      <div className="barra">
        <Logo />
        <button className="link" onClick={() => salir()}>
          <LogOut size={18} />
          Cerrar sesión
        </button>
      </div>
      <nav className="org-nav" aria-label="Área de trabajo">
        <button aria-pressed={!orgMode} onClick={() => setOrgMode(false)}>Mi seguimiento</button>
        <button aria-pressed={orgMode} onClick={() => setOrgMode(true)}>Instituciones</button>
      </nav>
      {orgMode ? <Instituciones sesion={session.current} /> : <>
      <div className="intro">
        <div>
          <span className="seguro">
            <CloudCheck size={16} />
            Firebase · Solo lectura
          </span>
          <h1>Mi seguimiento</h1>
          <p>
            Consulta del {date(fin)} a las {corte.slice(11, 16)} · Hora de
            Colombia
          </p>
        </div>
        <div className="filters">
          <Select
            icon={CalendarDays}
            aria-label="Periodo de tamizaje"
            value={dias}
            onChange={(e) => setDias(Number(e.target.value))}
          >
            {[7, 30, 90].map((n) => (
              <option key={n} value={n}>
                Últimos {n} días
              </option>
            ))}
          </Select>
          <button
            className="primary"
            disabled={cargando}
            onClick={() => cargar()}
          >
            <RefreshCw size={16} />
            {cargando ? "Consultando…" : "Actualizar"}
          </button>
        </div>
      </div>
      {Boolean(omitidos || agenda.conflictos) && (
        <p role="alert" className="alerta">
          Se excluyeron {omitidos} evaluaciones incompletas y{" "}
          {agenda.conflictos} historiales de agenda por revisar en la app.
        </p>
      )}
      <div className="stats">
        {metrics.map(([titulo, n, Icono, sub], i) => (
          <article className={"stat s" + i} key={titulo}>
            <span className="tile">
              <Icono size={20} />
            </span>
            <span>{titulo}</span>
            <strong>{n}</strong>
            <small>{sub}</small>
          </article>
        ))}
      </div>
      {rows.length ? (
        <div className="charts">
          <Chart rows={rows} fin={fin} dias={dias} />
          <Donut total={rows.length} values={valores} />
        </div>
      ) : (
        <article className="panel vacio">
          <h2>Sin tamizajes en este periodo</h2>
          <p>
            Amplía el periodo o pulsa Sincronizar ahora en la app con esta misma
            cuenta. Después actualiza el panel.
          </p>
        </article>
      )}
      <article className="panel">
        <h2>Agenda de mi cuenta</h2>
        <p>
          Las citas se interpretan en hora de Colombia. El filtro de días aplica
          a los tamizajes. Historial con semáforo válido · {registros.length}{" "}
          tamizajes.
        </p>
        {[
          "Vencidas",
          "Pendientes para hoy",
          "Próximos días",
          "Visitas realizadas en el historial",
        ].map((t, i) => (
          <div key={t} className="report">
            <span>{t}</span>
            <b>
              {
                [
                  agenda.vencidas,
                  agenda.hoy,
                  agenda.futuras,
                  agenda.realizadas,
                ][i]
              }
            </b>
          </div>
        ))}
      </article>
      <footer>
        <ShieldCheck size={17} />
        Solo aparecen los datos que esta cuenta ha sincronizado. No se incluyen
        registros de otras brigadas.
      </footer>
      </>}
    </main>
  );
}
