package co.edu.uniguajira.nutrilaguajira

import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var permiso: MethodChannel.Result? = null

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        MethodChannel(engine.dartExecutor.binaryMessenger, "nutri/visitas")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "programar" -> {
                            val horas = call.argument<List<Number>>("horas").orEmpty()
                            Avisos.reemplazar(this, horas.map { it.toLong() })
                            result.success(Avisos.habilitados(this))
                        }
                        "permitir" -> {
                            if (Build.VERSION.SDK_INT >= 33 && !Avisos.habilitados(this) && permiso == null) {
                                permiso = result
                                requestPermissions(arrayOf(android.Manifest.permission.POST_NOTIFICATIONS), 913)
                            } else result.success(Avisos.habilitados(this))
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: RuntimeException) {
                    result.error("avisos", "No se pudo activar el aviso", null)
                }
            }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 913) {
            permiso?.success(Avisos.habilitados(this))
            permiso = null
        }
    }
}
