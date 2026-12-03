package com.afsal.upispendtracker

import android.Manifest
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.app.KeyguardManager
import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricPrompt
import android.os.CancellationSignal
import android.content.ContentUris
import android.content.ContentValues
import android.os.Environment
import android.graphics.Bitmap
import android.provider.ContactsContract
import android.provider.MediaStore
import android.util.Size
import java.io.ByteArrayOutputStream
import android.provider.Telephony
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Hands a upi://pay link to one UPI app and returns whatever it sends back.
 * The app never moves money itself. Also reads bank alerts from the SMS
 * inbox (on the phone only) when the build allows it.
 */
class MainActivity : FlutterActivity() {
    private val channelName = "upi_spend_tracker/upi"
    private val smsChannelName = "upi_spend_tracker/sms"
    private val requestCode = 4242
    private val smsPermissionCode = 4243
    private val blockScreenshots = false // set true to block screenshots again
    private val contactCode = 4244
    private var contactResult: MethodChannel.Result? = null
    private var pending: MethodChannel.Result? = null
    private var smsPermissionResult: MethodChannel.Result? = null
    private val photoPermissionCode = 4245
    private var photoPermissionResult: MethodChannel.Result? = null
    private var lockResult: MethodChannel.Result? = null

    /** Only registered business senders (e.g. JD-CANBNK-S) reach Dart: never texts or OTPs from phone numbers. */
    private val dlt = Regex("^[A-Z0-9]{2}-[A-Z0-9]*[A-Z][A-Z0-9]*(-[A-Z0-9]{1,2})?$")

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // A QR copy left from a payment Pause never came back to.
        if (savedInstanceState == null) deleteTempQr()
        // No screenshots, screen recording or recent-apps thumbnail of balances.
        // Off for now so Afsal can take screenshots while testing (Nov 29).
        if (blockScreenshots) {
            window.setFlags(WindowManager.LayoutParams.FLAG_SECURE, WindowManager.LayoutParams.FLAG_SECURE)
        }
    }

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
                    // Person payments: UPI apps refuse them when another app
                    // starts them, so the UPI app is just opened and the user
                    // pays there.
                    "open" -> {
                        val pkg = call.argument<String>("package")
                        if (pkg.isNullOrEmpty() || installedUpiApps().none { it["package"] == pkg }) {
                            result.error("bad_app", "Not an installed UPI app.", null)
                        } else {
                            val launch = packageManager.getLaunchIntentForPackage(pkg)
                            if (launch == null) {
                                result.error("not_installed", "That UPI app can't be opened.", null)
                            } else {
                                try {
                                    startActivity(launch)
                                    result.success(true)
                                } catch (e: Exception) {
                                    result.error("not_installed", "That UPI app can't be opened.", null)
                                }
                            }
                        }
                    }
                    // A copy of a scanned QR as the newest photo, for the UPI
                    // app's gallery scan; deleted when he's back in Pause.
                    "saveTempQr" -> {
                        val png = call.argument<ByteArray>("png")
                        result.success(png != null && saveTempQr(png))
                    }
                    "deleteTempQr" -> {
                        deleteTempQr()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "upi_spend_tracker/contacts")
            .setMethodCallHandler { call, result ->
                if (call.method != "pick") return@setMethodCallHandler result.notImplemented()
                if (contactResult != null) return@setMethodCallHandler result.error("busy", "Already picking.", null)
                try {
                    contactResult = result
                    @Suppress("DEPRECATION")
                    startActivityForResult(Intent(Intent.ACTION_PICK, ContactsContract.Contacts.CONTENT_URI), contactCode)
                } catch (e: Exception) {
                    contactResult = null
                    result.success(null)
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "upi_spend_tracker/photos")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "latest" -> latestPhoto(result)
                    "request" -> requestPhotoPermission(result)
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "upi_spend_tracker/lock")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "available" -> result.success(lockAvailable())
                    "unlock" -> unlock(result)
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, smsChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "available" -> result.success(BuildConfig.SMS_ENABLED)
                    "hasPermission" -> result.success(hasSmsPermission())
                    "requestPermission" -> requestSmsPermission(result)
                    "recent" -> {
                        val offset = call.argument<Number>("offset")?.toInt() ?: 0
                        val limit = call.argument<Number>("limit")?.toInt() ?: 20
                        readRecent(offset, limit, result)
                    }
                    "read" -> {
                        val since = call.argument<Number>("since")?.toLong() ?: 0L
                        readSms(since, result)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /** App lock needs a phone screen lock (PIN, pattern or password). */
    private fun lockAvailable(): Boolean =
        Build.VERSION.SDK_INT >= 29 &&
            getSystemService(KeyguardManager::class.java)?.isDeviceSecure == true

    /** Fingerprint or face, with the phone's own PIN as the fallback. */
    private fun unlock(result: MethodChannel.Result) {
        if (!lockAvailable()) return result.success(false)
        if (lockResult != null) return result.error("busy", "Already asking.", null)
        lockResult = result
        val done = { ok: Boolean ->
            val r = lockResult
            lockResult = null
            r?.success(ok)
            Unit
        }
        try {
            val b = BiometricPrompt.Builder(this).setTitle("Pause")
            if (Build.VERSION.SDK_INT >= 30) {
                b.setAllowedAuthenticators(
                    BiometricManager.Authenticators.BIOMETRIC_WEAK or
                        BiometricManager.Authenticators.DEVICE_CREDENTIAL,
                )
            } else {
                @Suppress("DEPRECATION")
                b.setDeviceCredentialAllowed(true)
            }
            b.build().authenticate(
                CancellationSignal(),
                mainExecutor,
                object : BiometricPrompt.AuthenticationCallback() {
                    override fun onAuthenticationSucceeded(r: BiometricPrompt.AuthenticationResult?) {
                        done(true)
                    }
                    override fun onAuthenticationError(code: Int, msg: CharSequence?) {
                        done(false)
                    }
                },
            )
        } catch (e: Exception) {
            done(false)
        }
    }

    private fun hasSmsPermission(): Boolean =
        BuildConfig.SMS_ENABLED &&
            checkSelfPermission(Manifest.permission.READ_SMS) == PackageManager.PERMISSION_GRANTED

    private fun requestSmsPermission(result: MethodChannel.Result) {
        if (!BuildConfig.SMS_ENABLED) return result.success(false)
        if (hasSmsPermission()) return result.success(true)
        if (smsPermissionResult != null) return result.error("busy", "Already asking.", null)
        smsPermissionResult = result
        requestPermissions(arrayOf(Manifest.permission.READ_SMS), smsPermissionCode)
    }

    private fun photoPermissions(): Array<String> = when {
        Build.VERSION.SDK_INT >= 34 -> arrayOf(
            Manifest.permission.READ_MEDIA_IMAGES,
            Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED,
        )
        Build.VERSION.SDK_INT >= 33 -> arrayOf(Manifest.permission.READ_MEDIA_IMAGES)
        else -> arrayOf(Manifest.permission.READ_EXTERNAL_STORAGE)
    }

    /** Full or "selected photos" access both count. */
    private fun hasPhotoPermission(): Boolean = photoPermissions().any {
        checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED
    }

    /** Asked once only (first tap on the gallery sticker); never nags. */
    private fun requestPhotoPermission(result: MethodChannel.Result) {
        if (hasPhotoPermission()) {
            result.success(true)
            return
        }
        val prefs = getSharedPreferences("pause_device", MODE_PRIVATE)
        if (prefs.getBoolean("photos_asked", false) || photoPermissionResult != null) {
            result.success(false)
            return
        }
        prefs.edit().putBoolean("photos_asked", true).apply()
        photoPermissionResult = result
        requestPermissions(photoPermissions(), photoPermissionCode)
    }

    /** A small JPEG of the newest photo on the phone, or null. Stays on the phone. */
    private fun latestPhoto(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 29 || !hasPhotoPermission()) {
            result.success(null)
            return
        }
        Thread {
            val bytes: ByteArray? = try {
                newestThumbnail()
            } catch (e: Exception) {
                null
            }
            runOnUiThread { result.success(bytes) }
        }.start()
    }

    @androidx.annotation.RequiresApi(29)
    private fun newestThumbnail(): ByteArray? {
        val cursor = contentResolver.query(
            MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
            arrayOf(MediaStore.Images.Media._ID),
            null,
            null,
            "${MediaStore.Images.Media.DATE_ADDED} DESC",
        ) ?: return null
        val id = cursor.use { c -> if (c.moveToFirst()) c.getLong(0) else null } ?: return null
        val uri = ContentUris.withAppendedId(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, id)
        val bmp = contentResolver.loadThumbnail(uri, Size(160, 160), null)
        val out = ByteArrayOutputStream()
        bmp.compress(Bitmap.CompressFormat.JPEG, 85, out)
        return out.toByteArray()
    }

    /** Saves [png] to Pictures/Pause (Android 10+, no permission needed for own files). */
    private fun saveTempQr(png: ByteArray): Boolean {
        if (Build.VERSION.SDK_INT < 29) return false
        deleteTempQr()
        return try {
            val values = ContentValues().apply {
                put(MediaStore.Images.Media.DISPLAY_NAME, "pause-qr-${System.currentTimeMillis()}.png")
                put(MediaStore.Images.Media.MIME_TYPE, "image/png")
                put(MediaStore.Images.Media.RELATIVE_PATH, Environment.DIRECTORY_PICTURES + "/Pause")
                put(MediaStore.Images.Media.IS_PENDING, 1)
            }
            val uri = contentResolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values) ?: return false
            getSharedPreferences("pause_device", MODE_PRIVATE).edit().putString("temp_qr", uri.toString()).apply()
            contentResolver.openOutputStream(uri)?.use { it.write(png) } ?: run {
                deleteTempQr()
                return false
            }
            values.clear()
            values.put(MediaStore.Images.Media.IS_PENDING, 0)
            contentResolver.update(uri, values, null, null)
            true
        } catch (e: Exception) {
            deleteTempQr()
            false
        }
    }

    /** Deletes the saved QR copy, if one is left. */
    private fun deleteTempQr() {
        val prefs = getSharedPreferences("pause_device", MODE_PRIVATE)
        val saved = prefs.getString("temp_qr", null) ?: return
        try {
            contentResolver.delete(Uri.parse(saved), null, null)
        } catch (e: Exception) {
            // Already gone, or no longer ours (e.g. after a reinstall).
        }
        prefs.edit().remove("temp_qr").apply()
    }

    override fun onRequestPermissionsResult(code: Int, permissions: Array<out String>, grants: IntArray) {
        super.onRequestPermissionsResult(code, permissions, grants)
        if (code == photoPermissionCode) {
            val res = photoPermissionResult ?: return
            photoPermissionResult = null
            res.success(hasPhotoPermission())
            return
        }
        if (code != smsPermissionCode) return
        val res = smsPermissionResult ?: return
        smsPermissionResult = null
        res.success(grants.isNotEmpty() && grants[0] == PackageManager.PERMISSION_GRANTED)
    }

    /** Inbox messages newest first: looks at [limit] of them after skipping [offset], returns the business-sender ones. */
    private fun readRecent(offset: Int, limit: Int, result: MethodChannel.Result) {
        if (!hasSmsPermission()) return result.error("no_permission", "SMS permission not granted.", null)
        Thread {
            try {
                val rows = ArrayList<Map<String, Any?>>()
                contentResolver.query(
                    Telephony.Sms.Inbox.CONTENT_URI,
                    arrayOf(Telephony.Sms.ADDRESS, Telephony.Sms.BODY, Telephony.Sms.DATE),
                    null,
                    null,
                    "${Telephony.Sms.DATE} DESC",
                )?.use { c ->
                    val a = c.getColumnIndexOrThrow(Telephony.Sms.ADDRESS)
                    val b = c.getColumnIndexOrThrow(Telephony.Sms.BODY)
                    val d = c.getColumnIndexOrThrow(Telephony.Sms.DATE)
                    var scanned = 0
                    if (c.moveToPosition(offset)) {
                        do {
                            scanned++
                            val addr = c.getString(a)?.uppercase()
                            if (addr != null && dlt.matches(addr)) {
                                rows.add(mapOf("address" to addr, "body" to c.getString(b), "date" to c.getLong(d)))
                            }
                        } while (scanned < limit && c.moveToNext())
                    }
                }
                runOnUiThread { result.success(rows) }
            } catch (e: Exception) {
                runOnUiThread { result.error("read_failed", e.message, null) }
            }
        }.start()
    }

    /** Inbox messages newer than [since] (ms). Bodies stay on the phone. */
    private fun readSms(since: Long, result: MethodChannel.Result) {
        if (!hasSmsPermission()) return result.error("no_permission", "SMS permission not granted.", null)
        Thread {
            try {
                val rows = ArrayList<Map<String, Any?>>()
                contentResolver.query(
                    Telephony.Sms.Inbox.CONTENT_URI,
                    arrayOf(Telephony.Sms.ADDRESS, Telephony.Sms.BODY, Telephony.Sms.DATE),
                    "${Telephony.Sms.DATE} > ?",
                    arrayOf(since.toString()),
                    "${Telephony.Sms.DATE} ASC",
                )?.use { c ->
                    val a = c.getColumnIndexOrThrow(Telephony.Sms.ADDRESS)
                    val b = c.getColumnIndexOrThrow(Telephony.Sms.BODY)
                    val d = c.getColumnIndexOrThrow(Telephony.Sms.DATE)
                    while (c.moveToNext() && rows.size < 2000) {
                        val addr = c.getString(a)?.uppercase()
                        if (addr != null && dlt.matches(addr)) {
                            rows.add(mapOf("address" to addr, "body" to c.getString(b), "date" to c.getLong(d)))
                        }
                    }
                }
                runOnUiThread { result.success(rows) }
            } catch (e: Exception) {
                runOnUiThread { result.error("read_failed", e.message, null) }
            }
        }.start()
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
        // Only a named, installed UPI app, never Android's chooser.
        if (pkg.isNullOrEmpty() || installedUpiApps().none { it["package"] == pkg }) {
            result.error("bad_app", "Not an installed UPI app.", null)
            return
        }
        val launch = Intent(Intent.ACTION_VIEW, Uri.parse(uri)).setPackage(pkg)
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
        if (req == contactCode) {
            val res = contactResult ?: return
            contactResult = null
            val uri = data?.data
            if (resultCode != RESULT_OK || uri == null) return res.success(null)
            // The picker grants read access to this one contact only.
            val name = try {
                contentResolver.query(uri, arrayOf(ContactsContract.Contacts.DISPLAY_NAME), null, null, null)
                    ?.use { c -> if (c.moveToFirst()) c.getString(0) else null }
            } catch (e: Exception) {
                null
            } ?: return res.success(null)
            // The card's other rows (phone, notes, custom fields), where a
            // UPI ID may be written. Some phones don't allow this without
            // the contacts permission; then only the name comes back.
            var phone: String? = null
            val rows = ArrayList<String>()
            try {
                val entity = Uri.withAppendedPath(uri, ContactsContract.Contacts.Entity.CONTENT_DIRECTORY)
                contentResolver.query(
                    entity,
                    arrayOf(ContactsContract.Contacts.Entity.MIMETYPE, ContactsContract.Contacts.Entity.DATA1),
                    null, null, null,
                )?.use { c ->
                    while (c.moveToNext() && rows.size < 50) {
                        val mime = c.getString(0)
                        val v = c.getString(1)
                        if (v == null) {
                            // empty row
                        } else if (mime == ContactsContract.CommonDataKinds.Phone.CONTENT_ITEM_TYPE) {
                            if (phone == null) phone = v
                        } else if (v.length <= 500) {
                            rows.add(v)
                        }
                    }
                }
            } catch (e: Exception) {
            }
            return res.success(mapOf("name" to name, "phone" to phone, "data" to rows))
        }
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
