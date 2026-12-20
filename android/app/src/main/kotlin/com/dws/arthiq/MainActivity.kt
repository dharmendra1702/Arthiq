package com.dws.arthiq

import android.Manifest
import android.content.ClipData
import android.content.ContentResolver
import android.content.Context
import android.content.Intent
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.provider.Settings
import androidx.core.content.FileProvider
import java.io.File
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.view.WindowManager
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.PBEKeySpec
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Arthiq SMS bridge. Exposes one method, "readInbox", that returns inbox
 * messages newer than a timestamp. Messages are read on-device and handed to
 * Dart for parsing; nothing is stored or sent anywhere from here.
 */
class MainActivity : FlutterFragmentActivity() {
    private val channelName = "arthiq/sms"

    /** Which Quick add button opened the app ("expense", "income", "transfer"). */
    private var quickKind: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        grabQuick(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        grabQuick(intent)
    }

    private fun grabQuick(i: Intent?) {
        val q = i?.getStringExtra("arthiq_quick") ?: return
        quickKind = q
        i.removeExtra("arthiq_quick")
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "arthiq/widget")
            .setMethodCallHandler { call, result ->
                if (call.method == "update") {
                    ArthiqWidgetProvider.save(
                        applicationContext,
                        call.argument<String>("title") ?: "ARTHIQ",
                        call.argument<String>("amount") ?: "Arthiq",
                        call.argument<String>("sub") ?: "",
                        (call.argument<Number>("accent") ?: 0xFFD4AF37).toInt()
                    )
                    result.success(null)
                } else if (call.method == "quick") {
                    ArthiqQuickWidget.save(
                        applicationContext,
                        call.argument<String>("title") ?: "Add to Arthiq",
                        call.argument<String>("expense") ?: "Expense",
                        call.argument<String>("income") ?: "Income",
                        call.argument<String>("transfer") ?: "Transfer",
                        (call.argument<Number>("bg") ?: 0xFF15181B).toInt(),
                        (call.argument<Number>("fg") ?: 0xFFEDE8DA).toInt(),
                        (call.argument<Number>("muted") ?: 0xFF9A958A).toInt(),
                        (call.argument<Number>("accent") ?: 0xFFD4AF37).toInt(),
                        (call.argument<Number>("expenseColor") ?: 0xFFD64550).toInt(),
                        (call.argument<Number>("incomeColor") ?: 0xFF1E9E6A).toInt()
                    )
                    result.success(null)
                } else if (call.method == "budgets") {
                    ArthiqBudgetWidget.save(
                        applicationContext,
                        call.argument<String>("title") ?: "Budgets",
                        call.argument<String>("month") ?: "",
                        call.argument<String>("empty") ?: "",
                        call.argument<String>("rows") ?: "[]",
                        (call.argument<Number>("bg") ?: 0xFF15181B).toInt(),
                        (call.argument<Number>("fg") ?: 0xFFEDE8DA).toInt(),
                        (call.argument<Number>("muted") ?: 0xFF9A958A).toInt(),
                        (call.argument<Number>("track") ?: 0xFF2A2F33).toInt()
                    )
                    result.success(null)
                } else if (call.method == "takeQuick") {
                    val q = quickKind
                    quickKind = null
                    result.success(q)
                } else {
                    result.notImplemented()
                }
            }

        // Daily background check for a newer Arthiq, with a notification.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "arthiq/updates")
            .setMethodCallHandler { call, result ->
                if (call.method == "schedule") {
                    UpdateCheck.schedule(
                        applicationContext,
                        call.argument<String>("url") ?: "",
                        call.argument<String>("key") ?: "",
                        call.argument<String>("title") ?: "Arthiq {} is ready",
                        call.argument<String>("body") ?: "",
                        call.argument<String>("channel") ?: "App updates"
                    )
                    result.success(null)
                } else if (call.method == "cancel") {
                    UpdateCheck.cancel(applicationContext)
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }

        // Hides Arthiq from the recent-apps view and blocks screenshots while App lock is on.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "arthiq/secure")
            .setMethodCallHandler { call, result ->
                if (call.method == "setSecure") {
                    val on = call.argument<Boolean>("on") ?: false
                    runOnUiThread {
                        if (on) window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        else window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    }
                    result.success(null)
                } else if (call.method == "androidVersion") {
                    result.success(android.os.Build.VERSION.RELEASE ?: "")
                } else if (call.method == "pbkdf2") {
                    // Fast native PBKDF2 so the vault opens in well under a second.
                    val pin = call.argument<String>("pin") ?: ""
                    val salt = call.argument<ByteArray>("salt") ?: ByteArray(0)
                    val rounds = call.argument<Int>("rounds") ?: 200000
                    val bits = (call.argument<Int>("bytes") ?: 64) * 8
                    Thread {
                        try {
                            val key = SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256")
                                .generateSecret(PBEKeySpec(pin.toCharArray(), salt, rounds, bits))
                                .encoded
                            runOnUiThread { result.success(key) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("PBKDF2", e.message, null) }
                        }
                    }.start()
                } else if (call.method == "keystoreSeal") {
                    try {
                        result.success(sealWithKeystore(call.argument<ByteArray>("data") ?: ByteArray(0)))
                    } catch (e: Exception) {
                        result.error("SEAL", e.message, null)
                    }
                } else if (call.method == "keystoreOpen") {
                    try {
                        result.success(openWithKeystore(call.argument<ByteArray>("data") ?: ByteArray(0)))
                    } catch (e: Exception) {
                        result.error("OPEN", e.message, null)
                    }
                } else if (call.method == "deviceInfo") {
                    result.success(mapOf(
                        "model" to "${Build.MANUFACTURER} ${Build.MODEL}",
                        "os" to "Android ${Build.VERSION.RELEASE}",
                        "abi" to (Build.SUPPORTED_ABIS.firstOrNull() ?: "")
                    ))
                } else if (call.method == "networkType") {
                    result.success(networkType())
                } else if (call.method == "installApk") {
                    result.success(installApk(call.argument<String>("path") ?: ""))
                } else if (call.method == "keystoreForget") {
                    try {
                        val ks = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
                        if (ks.containsAlias(VAULT_ALIAS)) ks.deleteEntry(VAULT_ALIAS)
                    } catch (ignored: Exception) {
                    }
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                if (call.method == "diagnose") {
                    // Is READ_SMS in this install's manifest, and is it allowed?
                    val declared = try {
                        val info = packageManager.getPackageInfo(
                            packageName, PackageManager.GET_PERMISSIONS
                        )
                        info.requestedPermissions?.contains(Manifest.permission.READ_SMS) == true
                    } catch (e: Exception) {
                        false
                    }
                    val granted = checkSelfPermission(Manifest.permission.READ_SMS) ==
                        PackageManager.PERMISSION_GRANTED
                    result.success(
                        mapOf(
                            "declared" to declared,
                            "granted" to granted,
                            "sdk" to Build.VERSION.SDK_INT
                        )
                    )
                    return@setMethodCallHandler
                }

                if (call.method != "readInbox") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }

                if (checkSelfPermission(Manifest.permission.READ_SMS)
                    != PackageManager.PERMISSION_GRANTED
                ) {
                    result.error("PERMISSION", "READ_SMS is not granted", null)
                    return@setMethodCallHandler
                }

                val since = (call.argument<Number>("since") ?: 0).toLong()
                val limit = (call.argument<Number>("limit") ?: 600).toInt()

                Thread {
                    try {
                        val rows = readInbox(since, limit)
                        runOnUiThread { result.success(rows) }
                    } catch (e: Exception) {
                        runOnUiThread { result.error("READ", e.message, null) }
                    }
                }.start()
            }
    }

    /** "wifi", "mobile", "none" or "other": used by Drive backup's Wi-Fi only switch. */
    private fun networkType(): String {
        return try {
            val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
            val caps = cm.getNetworkCapabilities(cm.activeNetwork) ?: return "none"
            when {
                caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) ||
                    caps.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET) -> "wifi"
                caps.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) -> "mobile"
                else -> if (cm.isActiveNetworkMetered) "mobile" else "other"
            }
        } catch (e: Exception) {
            "other"
        }
    }

    /**
     * Opens Android's installer for a downloaded update. Returns "ok",
     * "permission" (the person must first allow installs from Arthiq; the
     * settings page is opened for them) or "error".
     */
    private fun installApk(path: String): String {
        return try {
            val src = File(path)
            if (!src.exists()) return "error: the downloaded file is missing"
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                !packageManager.canRequestPackageInstalls()
            ) {
                val i = Intent(
                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                    Uri.parse("package:$packageName")
                )
                i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                startActivity(i)
                return "permission"
            }
            // Copy into a folder the FileProvider is sure to cover, so the
            // download location can never be the reason this fails.
            val dir = File(cacheDir, "updates")
            dir.mkdirs()
            val file = File(dir, "arthiq-update.apk")
            src.copyTo(file, overwrite = true)
            try { src.delete() } catch (ignored: Exception) {}
            val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
            val flags = Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK
            val mime = "application/vnd.android.package-archive"
            try {
                val i = Intent(Intent.ACTION_INSTALL_PACKAGE)
                i.setDataAndType(uri, mime)
                i.clipData = ClipData.newRawUri("", uri)
                i.addFlags(flags)
                i.putExtra(Intent.EXTRA_NOT_UNKNOWN_SOURCE, true)
                startActivity(i)
            } catch (first: Exception) {
                val i = Intent(Intent.ACTION_VIEW)
                i.setDataAndType(uri, mime)
                i.clipData = ClipData.newRawUri("", uri)
                i.addFlags(flags)
                startActivity(i)
            }
            "ok"
        } catch (e: Exception) {
            "error: " + e.javaClass.simpleName + " " + (e.message ?: "").take(140)
        }
    }

    private fun readInbox(since: Long, limit: Int): List<Map<String, Any?>> {
        val uri = Uri.parse("content://sms/inbox")
        val projection = arrayOf("address", "body", "date")
        val out = ArrayList<Map<String, Any?>>()

        val cursor = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val args = Bundle().apply {
                putString(ContentResolver.QUERY_ARG_SQL_SELECTION, "date > ?")
                putStringArray(
                    ContentResolver.QUERY_ARG_SQL_SELECTION_ARGS,
                    arrayOf(since.toString())
                )
                putString(ContentResolver.QUERY_ARG_SQL_SORT_ORDER, "date DESC")
                putInt(ContentResolver.QUERY_ARG_LIMIT, limit)
            }
            contentResolver.query(uri, projection, args, null)
        } else {
            contentResolver.query(
                uri, projection, "date > ?", arrayOf(since.toString()), "date DESC"
            )
        }

        cursor?.use { c ->
            val iAddress = c.getColumnIndex("address")
            val iBody = c.getColumnIndex("body")
            val iDate = c.getColumnIndex("date")
            while (c.moveToNext() && out.size < limit) {
                out.add(
                    mapOf(
                        "address" to c.getString(iAddress),
                        "body" to c.getString(iBody),
                        "date" to c.getLong(iDate)
                    )
                )
            }
        }
        return out
    }

    private val VAULT_ALIAS = "arthiq_vault_key"

    /** AES-GCM with a hardware-backed key that never leaves the Android Keystore. */
    private fun vaultKey(): SecretKey {
        val ks = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (ks.getKey(VAULT_ALIAS, null) as? SecretKey)?.let { return it }
        val gen = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        gen.init(
            KeyGenParameterSpec.Builder(
                VAULT_ALIAS,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
            )
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .build()
        )
        return gen.generateKey()
    }

    private fun sealWithKeystore(plain: ByteArray): ByteArray {
        val c = Cipher.getInstance("AES/GCM/NoPadding")
        c.init(Cipher.ENCRYPT_MODE, vaultKey())
        return c.iv + c.doFinal(plain) // 12-byte iv first
    }

    private fun openWithKeystore(blob: ByteArray): ByteArray {
        val c = Cipher.getInstance("AES/GCM/NoPadding")
        c.init(Cipher.DECRYPT_MODE, vaultKey(), GCMParameterSpec(128, blob.copyOfRange(0, 12)))
        return c.doFinal(blob.copyOfRange(12, blob.size))
    }
}
