package co.edu.uniguajira.nutrilaguajira

import android.app.*
import android.content.*
import android.os.Build

/** Solo se conservan horas. Una alarma inexacta atiende el siguiente grupo. */
class Avisos : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val horas = preferencias(context).getStringSet("horas", emptySet()).orEmpty()
            .mapNotNull { it.toLongOrNull() }
        val ahora = System.currentTimeMillis()
        val pendientes = horas.filter { it > ahora }
        reemplazar(context, pendientes)
        if (pendientes.size == horas.size || !habilitados(context)) return
        val abrir = PendingIntent.getActivity(context, 0,
            Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        @Suppress("DEPRECATION")
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(context, CANAL)
                      else Notification.Builder(context)
        val aviso = builder.setSmallIcon(android.R.drawable.ic_popup_reminder)
            .setContentTitle("NutriLaGuajira")
            .setContentText("Tienes visitas pendientes. Revisa tu agenda.")
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setContentIntent(abrir).setAutoCancel(true).build()
        try {
            context.getSystemService(NotificationManager::class.java)!!.notify(913, aviso)
        } catch (_: SecurityException) {
            // El usuario puede revocar el permiso mientras llega el aviso.
        }
    }

    companion object {
        private const val CANAL = "agenda"
        private fun preferencias(c: Context) = c.getSharedPreferences(CANAL, Context.MODE_PRIVATE)

        fun habilitados(c: Context): Boolean {
            val gestor = c.getSystemService(NotificationManager::class.java)!!
            if (Build.VERSION.SDK_INT >= 26) {
                gestor.createNotificationChannel(NotificationChannel(CANAL, "Visitas", NotificationManager.IMPORTANCE_DEFAULT))
                if (gestor.getNotificationChannel(CANAL).importance == NotificationManager.IMPORTANCE_NONE) return false
            }
            return Build.VERSION.SDK_INT < 24 || gestor.areNotificationsEnabled()
        }

        fun reemplazar(c: Context, horas: List<Long>) {
            val alarmas = c.getSystemService(AlarmManager::class.java)!!
            val aviso = PendingIntent.getBroadcast(c, 913, Intent(c, Avisos::class.java), PendingIntent.FLAG_IMMUTABLE)
            alarmas.cancel(aviso)
            preferencias(c).edit().putStringSet("horas", horas.map { it.toString() }.toSet()).apply()
            val siguiente = horas.minOrNull()
            if (siguiente == null) c.getSystemService(NotificationManager::class.java)!!.cancel(913)
            else alarmas.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, siguiente, aviso)
        }
    }
}
