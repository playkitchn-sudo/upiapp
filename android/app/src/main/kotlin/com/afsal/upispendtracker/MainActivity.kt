package com.afsal.upispendtracker

import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Hands a upi://pay link to one UPI app and returns whatever it sends back.
 * The app never moves money itself.
 */
class MainActivity : FlutterActivity() {
    private val channelName = "upi_spend_tracker/upi"
    private val requestCode = 4242
    private var pending: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "installedUpiApps" -> result.success(installedUpiApps())
                    "pay" -> {
                        val uri = call.argument<String>("uri")
                        val pkg = call.argument<String>("package")
                        pay(uri, pkg, result)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun upiIntent(): Intent =
        Intent(Intent.ACTION_VIEW, Uri.parse("upi://pay"))

    @Suppress("DEPRECATION")
    private fun installedUpiApps(): List<Map<String, String>> {
        val pm = packageManager
        val list = if (Build.VERSION.SDK_INT >= 33) {
            pm.queryIntentActivities(upiIntent(), PackageManager.ResolveInfoFlags.of(0))
        } else {
            pm.queryIntentActivities(upiIntent(), 0)
        }
        return list.map {
            mapOf(
                "package" to it.activityInfo.packageName,
                "name" to it.loadLabel(pm).toString(),
            )
        }.distinctBy { it["package"] }
    }

    private fun pay(uri: String?, pkg: String?, result: MethodChannel.Result) {
        if (pending != null) {
            result.error("busy", "A payment is already open.", null)
            return
        }
        if (uri == null || !uri.startsWith("upi://pay?")) {
            result.error("bad_uri", "Not a UPI payment link.", null)
            return
        }
        val intent = Intent(Intent.ACTION_VIEW, Uri.parse(uri))
        if (!pkg.isNullOrEmpty()) intent.setPackage(pkg)
        val launch = if (pkg.isNullOrEmpty()) Intent.createChooser(intent, "Pay with") else intent
        try {
            pending = result
            startActivityForResult(launch, requestCode)
        } catch (e: ActivityNotFoundException) {
            pending = null
            result.error("not_installed", "That UPI app is not installed.", null)
        } catch (e: Exception) {
            pending = null
            result.error("launch_failed", e.message, null)
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(req: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(req, resultCode, data)
        if (req != requestCode) return
        val res = pending ?: return
        pending = null
        val extras = HashMap<String, String>()
        data?.extras?.let { b ->
            for (key in b.keySet()) {
                @Suppress("DEPRECATION")
                val v = b.get(key)
                if (v != null) extras[key] = v.toString()
            }
        }
        res.success(
            mapOf(
                "resultCode" to resultCode,
                "hasData" to (data != null),
                "extras" to extras,
            )
        )
    }
}
