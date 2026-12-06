package works.vina.vibecodingarena.aine

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "works.vina.vibecodingarena.aine/call"
    private val callPermissionRequestCode = 113
    private var pendingPermissionResult: MethodChannel.Result? = null

    // Le canal délègue les appels au système Android : l'app décide, Android exécute.
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName).setMethodCallHandler { call, result ->
            when (call.method) {
                "hasCallPermission" -> {
                    val granted = checkSelfPermission(Manifest.permission.CALL_PHONE) == PackageManager.PERMISSION_GRANTED
                    result.success(granted)
                }
                "requestCallPermission" -> {
                    if (checkSelfPermission(Manifest.permission.CALL_PHONE) == PackageManager.PERMISSION_GRANTED) {
                        result.success(true)
                    } else if (pendingPermissionResult != null) {
                        result.error("busy", "Une demande d'autorisation est déjà en cours.", null)
                    } else {
                        pendingPermissionResult = result
                        requestPermissions(arrayOf(Manifest.permission.CALL_PHONE), callPermissionRequestCode)
                    }
                }
                "placeDirectCall" -> {
                    val number = if (call.arguments is Map<*, *>) {
                        call.argument<String>("number")
                    } else {
                        call.arguments as? String
                    }
                    if (number.isNullOrBlank()) {
                        result.error("invalid_number", "Numéro manquant.", null)
                    } else {
                        try {
                            val intent = Intent(Intent.ACTION_CALL, Uri.parse("tel:" + Uri.encode(number)))
                            startActivity(intent)
                            result.success(null)
                        } catch (e: Exception) {
                            result.error("call_failed", "L'appel n'a pas pu se lancer.", e.message)
                        }
                    }
                }
                "openDialer" -> {
                    val number = if (call.arguments is Map<*, *>) {
                        call.argument<String>("number")
                    } else {
                        call.arguments as? String
                    }
                    if (number.isNullOrBlank()) {
                        result.error("invalid_number", "Numéro manquant.", null)
                    } else {
                        try {
                            val intent = Intent(Intent.ACTION_DIAL, Uri.parse("tel:" + Uri.encode(number)))
                            startActivity(intent)
                            result.success(null)
                        } catch (e: Exception) {
                            result.error("call_failed", "L'appel n'a pas pu se lancer.", e.message)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    // onRequestPermissionsResult complète le Result conservé lors de requestCallPermission une fois le choix fait par l'utilisateur.
    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != callPermissionRequestCode) return

        val callback = pendingPermissionResult ?: return
        pendingPermissionResult = null

        val granted = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
        callback.success(granted)
    }
}
