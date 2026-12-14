import "@fontsource-variable/manrope/index.css";
import "./styles.css";
export const metadata = {
  title: "NutriLaGuajira · Panel institucional",
  description:
    "Demostración de seguimiento nutricional comunitario con casos ficticios.",
};
export default function Layout({ children }) {
  return (
    <html lang="es">
      <body>{children}</body>
    </html>
  );
}
