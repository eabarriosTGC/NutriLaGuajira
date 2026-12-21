import { readFileSync } from "node:fs";

// Configuración pública de cliente, sin cuenta de servicio. La demo independiente
// no recibe credenciales ni habilita el acceso a Firebase.
const preview =
  process.env.VERCEL_ENV === "preview" &&
  [
    "feat/panel-firebase",
    "feat/gestion-institucional",
    "feat/controles-nutricionales",
  ].includes(process.env.VERCEL_GIT_COMMIT_REF);
let key = process.env.NUTRI_FIREBASE_WEB_KEY || "";
if (preview && !key) {
  const config = JSON.parse(
    readFileSync(
      new URL(
        "../entrega_avance1_nutrilaguajira/nutrilaguajira/android/app/google-services.json",
        import.meta.url,
      ),
      "utf8",
    ),
  );
  if (config.project_info.project_id !== "nutrilaguajira")
    throw Error("Proyecto de Firebase inesperado");
  key = config.client.find(
    (c) =>
      c.client_info.android_client_info.package_name ===
      "co.edu.uniguajira.nutrilaguajira",
  )?.api_key[0]?.current_key;
  if (!key) throw Error("Falta la configuración de cliente de Firebase");
}
export default {
  output: "export",
  devIndicators: false,
  experimental: { cpus: 2 },
  env: {
    NEXT_PUBLIC_NUTRI_KEY:
      preview || process.env.NODE_ENV === "development" ? key : "",
  },
};
