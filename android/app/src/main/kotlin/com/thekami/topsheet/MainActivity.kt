package com.thekami.topsheet

import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import com.google.android.play.core.appupdate.AppUpdateManager
import com.google.android.play.core.appupdate.AppUpdateManagerFactory
import com.google.android.play.core.appupdate.AppUpdateOptions
import com.google.android.play.core.install.InstallStateUpdatedListener
import com.google.android.play.core.install.model.AppUpdateType
import com.google.android.play.core.install.model.InstallStatus
import com.google.android.play.core.install.model.UpdateAvailability
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val INSTALL_CHANNEL = "topsheet/install_source"
    private val PLAY_UPDATE_CHANNEL = "topsheet/play_update"
    private val PLAY_UPDATE_REQUEST_CODE = 0x5177

    private lateinit var appUpdateManager: AppUpdateManager
    private var pendingUpdateResult: MethodChannel.Result? = null
    private var playChannel: MethodChannel? = null
    private val installListener = InstallStateUpdatedListener { state ->
        if (state.installStatus() == InstallStatus.DOWNLOADED) {
            playChannel?.invokeMethod("updateDownloaded", null)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        val prefs = getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE)
        when (prefs.getString("flutter.themeMode", "system")) {
            "light" -> setTheme(R.style.LaunchThemeLight)
            "dark" -> setTheme(R.style.LaunchThemeDark)
        }
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        pendingUpdateResult = null
        appUpdateManager = AppUpdateManagerFactory.create(this)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, INSTALL_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getInstaller" -> result.success(installerPackageName())
                    "getSupportedAbis" -> result.success(Build.SUPPORTED_ABIS.toList())
                    else -> result.notImplemented()
                }
            }

        playChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PLAY_UPDATE_CHANNEL)
        playChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "checkForUpdate" -> checkForPlayUpdate(result)
                "startFlexibleUpdate" -> startFlexiblePlayUpdate(result)
                "completeFlexibleUpdate" -> completeFlexiblePlayUpdate(result)
                else -> result.notImplemented()
            }
        }
        appUpdateManager.registerListener(installListener)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        if (::appUpdateManager.isInitialized) appUpdateManager.unregisterListener(installListener)
        playChannel?.setMethodCallHandler(null)
        playChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private fun installerPackageName(): String? {
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                packageManager.getInstallSourceInfo(packageName).installingPackageName
            } else {
                @Suppress("DEPRECATION")
                packageManager.getInstallerPackageName(packageName)
            }
        } catch (e: PackageManager.NameNotFoundException) {
            null
        }
    }

    private fun checkForPlayUpdate(result: MethodChannel.Result) {
        appUpdateManager.appUpdateInfo
            .addOnSuccessListener { info ->
                val availability = info.updateAvailability()
                result.success(
                    mapOf(
                        "updateAvailable" to (
                            availability == UpdateAvailability.UPDATE_AVAILABLE ||
                                availability ==
                                    UpdateAvailability.DEVELOPER_TRIGGERED_UPDATE_IN_PROGRESS
                            ),
                        "availableVersionCode" to info.availableVersionCode(),
                        "downloaded" to (info.installStatus() == InstallStatus.DOWNLOADED)
                    )
                )
            }
            .addOnFailureListener { error ->
                result.error("play_update_unavailable", error.message, null)
            }
    }

    private fun startFlexiblePlayUpdate(result: MethodChannel.Result) {
        if (pendingUpdateResult != null) {
            result.success(false)
            return
        }
        appUpdateManager.appUpdateInfo
            .addOnSuccessListener { info ->
                if (info.updateAvailability() != UpdateAvailability.UPDATE_AVAILABLE) {
                    result.success(false)
                    return@addOnSuccessListener
                }
                // Already downloaded: nothing more to start.
                if (info.installStatus() == InstallStatus.DOWNLOADED) {
                    result.success(true)
                    return@addOnSuccessListener
                }
                if (!info.isUpdateTypeAllowed(AppUpdateType.FLEXIBLE)) {
                    result.success(false)
                    return@addOnSuccessListener
                }
                try {
                    pendingUpdateResult = result
                    val started = appUpdateManager.startUpdateFlowForResult(
                        info,
                        this,
                        AppUpdateOptions.newBuilder(AppUpdateType.FLEXIBLE).build(),
                        PLAY_UPDATE_REQUEST_CODE
                    )
                    if (!started) {
                        pendingUpdateResult = null
                        result.success(false)
                    }
                } catch (error: Exception) {
                    pendingUpdateResult = null
                    result.error("play_update_failed", error.message, null)
                }
            }
            .addOnFailureListener { error ->
                result.error("play_update_unavailable", error.message, null)
            }
    }

    private fun completeFlexiblePlayUpdate(result: MethodChannel.Result) {
        try {
            appUpdateManager.completeUpdate()
                .addOnSuccessListener { result.success(true) }
                .addOnFailureListener { error ->
                    result.error("play_update_failed", error.message, null)
                }
        } catch (error: Exception) {
            result.error("play_update_failed", error.message, null)
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == PLAY_UPDATE_REQUEST_CODE) {
            val pending = pendingUpdateResult
            pendingUpdateResult = null
            pending?.success(resultCode == Activity.RESULT_OK)
        }
        super.onActivityResult(requestCode, resultCode, data)
    }
}
