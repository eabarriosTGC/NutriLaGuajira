export const municipios = ["Maicao", "Uribia", "Manaure", "Riohacha"];
export const personal = [
  "Ana Díaz",
  "Luis Mejía",
  "Sara López",
  "Elena Ríos",
  "Daniel Solano",
  "Lina Cruz",
];
export const brigadas = ["Brigada Norte", "Brigada Centro", "Brigada Sur"];
export const estados = ["Verde", "Amarillo", "Rojo"];
export const dia = 86400000;
export function hoy() {
  return new Date(Date.now() - 5 * 3600000).toISOString().slice(0, 10);
}
export function fecha(f, n = 0) {
  return new Date(Date.parse(f) + n * dia).toISOString().slice(0, 10);
}
export function datos(fin) {
  let seed = 321;
  const random = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
  const rows = [];
  for (let i = 89; i >= 0; i--) {
    const total = 8 + Math.floor(18 * random()) + (i % 7 === 0 ? 6 : 0);
    for (let j = 0; j < total; j++) {
      const n = rows.length + 1,
        value = random(),
        color = value < 0.68 ? 0 : value < 0.91 ? 1 : 2;
      const municipio = municipios[Math.floor(random() * 4)],
        persona = Math.floor(random() * 6);
      const f = fecha(fin, -i),
        h = String(8 + (j % 9)).padStart(2, "0") + ":" + (j % 2 ? "30" : "00");
      const cita =
        color || random() < 0.22 ? fecha(f, Math.floor(random() * 12) + 1) : "";
      const cerrada = cita && cita < fin && random() < 0.8;
      const remision = color === 2 || (color === 1 && random() < 0.25);
      rows.push({
        id: "NG-" + String(n).padStart(4, "0"),
        municipio,
        fecha: f,
        color,
        persona,
        cita,
        h,
        cerrada: !!cerrada,
        remision: remision ? (random() < 0.68 ? "Recibida" : "Pendiente") : "",
        historial: [],
      });
    }
  }
  return rows;
}
export function estado(r, fin) {
  if (r.cerrada) return "Realizada";
  if (!r.cita) return "Sin programar";
  return r.cita < fin ? "Vencida" : r.cita === fin ? "Hoy" : "Programada";
}
export function seleccionar(rows, fin, dias, municipio) {
  const inicio = fecha(fin, 1 - dias);
  return rows.filter(
    (r) =>
      r.fecha >= inicio &&
      r.fecha <= fin &&
      (!municipio || r.municipio === municipio),
  );
}
export function cambiar(r, accion, valor, fin) {
  const copia = { ...r, historial: [...r.historial] };
  let nota = accion;
  if (accion === "Responsable" && personal[valor] && Number.isInteger(valor)) {
    copia.persona = valor;
    nota += " · " + personal[valor];
  } else if (
    accion === "Visita" &&
    /^\d{4}-\d\d-\d\d$/.test(valor) &&
    valor >= fin &&
    fecha(valor) === valor
  ) {
    copia.cita = valor;
    copia.cerrada = false;
    nota += " · " + valor;
  } else if (
    accion === "Visita realizada" &&
    r.cita &&
    !r.cerrada &&
    r.cita <= fin
  )
    copia.cerrada = true;
  else if (accion === "Acuse registrado" && r.remision === "Pendiente")
    copia.remision = "Recibida";
  else if (
    accion === "Intervención" &&
    [
      "Contacto telefónico",
      "Orientación familiar",
      "Visita domiciliaria",
    ].includes(valor)
  )
    nota += " · " + valor;
  else throw Error("Movimiento no válido");
  copia.historial.unshift({ fecha: fin, nota });
  return copia;
}
export function resumen(rows, fin) {
  const porColor = estados.map(
    (_, i) => rows.filter((r) => r.color === i).length,
  );
  const abiertas = rows.filter((r) => r.cita && !r.cerrada);
  return {
    porColor,
    abiertas,
    vencidas: abiertas.filter((r) => estado(r, fin) === "Vencida"),
    remisiones: rows.filter((r) => r.remision === "Pendiente"),
  };
}
