package com.example.keuangan

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.location.LocationManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import com.google.android.gms.location.Geofence
import com.google.android.gms.location.GeofencingRequest
import com.google.android.gms.location.LocationServices
import com.google.android.gms.location.Priority
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID

object PlaceReminder {
    const val CHANNEL = "dafmoney/places"
    private const val PREFS = "dafmoney_places"
    private const val MAX_PLACES = 20

    private fun prefs(context: Context) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun places(context: Context): List<JSONObject> {
        val array = JSONArray(prefs(context).getString("places", "[]"))
        return (0 until array.length()).map { array.getJSONObject(it) }
    }

    private fun save(context: Context, list: List<JSONObject>) {
        prefs(context).edit().putString("places", JSONArray(list).toString()).apply()
    }

    private fun has(context: Context, permission: String) =
        ContextCompat.checkSelfPermission(context, permission) == PackageManager.PERMISSION_GRANTED

    private fun permission(context: Context): String = when {
        !has(context, Manifest.permission.ACCESS_FINE_LOCATION) -> "location"
        Build.VERSION.SDK_INT >= 29 &&
            !has(context, Manifest.permission.ACCESS_BACKGROUND_LOCATION) -> "background"
        !NotificationManagerCompat.from(context).areNotificationsEnabled() -> "notification"
        else -> "granted"
    }

    private fun request(activity: Activity) {
        val asked = prefs(activity)
        val step = permission(activity)
        if (step == "granted") return
        if (asked.getBoolean("asked_$step", false) || step == "notification") {
            activity.startActivity(
                Intent(
                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    Uri.fromParts("package", activity.packageName, null)
                )
            )
            return
        }
        asked.edit().putBoolean("asked_$step", true).apply()
        val wanted = if (step == "background") {
            arrayOf(Manifest.permission.ACCESS_BACKGROUND_LOCATION)
        } else {
            arrayOf(
                Manifest.permission.ACCESS_FINE_LOCATION,
                Manifest.permission.ACCESS_COARSE_LOCATION
            )
        }
        ActivityCompat.requestPermissions(activity, wanted, 7201)
    }

    private fun pendingIntent(context: Context, extra: Int = PendingIntent.FLAG_UPDATE_CURRENT): PendingIntent? {
        val mutable = if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0
        return PendingIntent.getBroadcast(
            context,
            7202,
            Intent(context, PlaceReminderReceiver::class.java),
            extra or mutable
        )
    }

    @SuppressLint("MissingPermission")
    fun invalidate(context: Context) {
        prefs(context).edit().remove("signature").apply()
    }

    private fun locationOn(context: Context): Boolean {
        val manager = context.getSystemService(LocationManager::class.java)
        return manager.isProviderEnabled(LocationManager.GPS_PROVIDER) ||
            manager.isProviderEnabled(LocationManager.NETWORK_PROVIDER)
    }

    @SuppressLint("MissingPermission")
    fun register(context: Context) {
        if (!locationOn(context)) invalidate(context)
        val signature = listOf(
            prefs(context).getBoolean("enabled", false),
            permission(context),
            prefs(context).getString("places", "[]")
        ).joinToString("|")
        val alive = pendingIntent(context, PendingIntent.FLAG_NO_CREATE) != null
        val fresh = System.currentTimeMillis() - prefs(context).getLong("registered_at", 0L) <
            24 * 60 * 60 * 1000
        if (alive && fresh && prefs(context).getString("signature", null) == signature) return
        invalidate(context)
        val client = LocationServices.getGeofencingClient(context)
        val intent = pendingIntent(context) ?: return
        client.removeGeofences(intent).addOnCompleteListener {
            val list = places(context)
            if (!prefs(context).getBoolean("enabled", false) || list.isEmpty() ||
                permission(context) != "granted"
            ) return@addOnCompleteListener
            val fences = list.map {
                Geofence.Builder()
                    .setRequestId(it.getString("id"))
                    .setCircularRegion(it.getDouble("lat"), it.getDouble("lng"), 100f)
                    .setExpirationDuration(Geofence.NEVER_EXPIRE)
                    .setTransitionTypes(Geofence.GEOFENCE_TRANSITION_DWELL)
                    .setLoiteringDelay(5 * 60 * 1000)
                    .build()
            }
            val request = GeofencingRequest.Builder()
                .setInitialTrigger(0)
                .addGeofences(fences)
                .build()
            client.addGeofences(request, intent).addOnSuccessListener {
                prefs(context).edit()
                    .putString("signature", signature)
                    .putLong("registered_at", System.currentTimeMillis())
                    .apply()
            }
        }
    }

    fun notify(context: Context, id: String) {
        if (!prefs(context).getBoolean("enabled", false)) return
        val place = places(context).firstOrNull { it.getString("id") == id } ?: return
        val now = System.currentTimeMillis()
        if (now - prefs(context).getLong("last_$id", 0L) < 4 * 60 * 60 * 1000) return
        prefs(context).edit().putLong("last_$id", now).apply()
        val manager = context.getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(
                NotificationChannel(
                    "place_channel",
                    "Pengingat Lokasi",
                    NotificationManager.IMPORTANCE_HIGH
                )
            )
        }
        val open = PendingIntent.getActivity(
            context,
            id.hashCode(),
            Intent(context, QuickAddActivity::class.java)
                .putExtra("type", "expense")
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val notification = NotificationCompat.Builder(context, "place_channel")
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("Lagi di ${place.getString("name")}?")
            .setContentText("Jangan lupa catat jajannya.")
            .setContentIntent(open)
            .addAction(0, "Catat sekarang", open)
            .setAutoCancel(true)
            .build()
        try {
            manager.notify(id.hashCode(), notification)
        } catch (_: SecurityException) {
        }
    }

    @SuppressLint("MissingPermission")
    fun handle(activity: Activity, call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "status" -> result.success(
                mapOf(
                    "enabled" to prefs(activity).getBoolean("enabled", false),
                    "permission" to permission(activity),
                    "places" to places(activity).map {
                        mapOf("id" to it.getString("id"), "name" to it.getString("name"))
                    }
                )
            )
            "requestPermission" -> {
                request(activity)
                result.success(null)
            }
            "setEnabled" -> {
                prefs(activity).edit().putBoolean("enabled", call.arguments as Boolean).apply()
                register(activity)
                result.success(null)
            }
            "refresh" -> {
                register(activity)
                result.success(null)
            }
            "remove" -> {
                save(activity, places(activity).filter { it.getString("id") != call.arguments })
                register(activity)
                result.success(null)
            }
            "clear" -> {
                prefs(activity).edit().clear().apply()
                register(activity)
                result.success(null)
            }
            "addHere" -> {
                if (permission(activity) != "granted") {
                    result.error("permission", "Izin lokasi belum lengkap.", null)
                } else if (places(activity).size >= MAX_PLACES) {
                    result.error("limit", "Maksimal $MAX_PLACES tempat.", null)
                } else {
                    LocationServices.getFusedLocationProviderClient(activity)
                        .getCurrentLocation(Priority.PRIORITY_HIGH_ACCURACY, null)
                        .addOnSuccessListener { location ->
                            if (location == null || location.accuracy > 100f) {
                                result.error(
                                    "location",
                                    "Lokasi belum akurat. Nyalakan GPS lalu coba lagi.",
                                    null
                                )
                            } else {
                                val place = JSONObject()
                                    .put("id", UUID.randomUUID().toString())
                                    .put("name", call.arguments as String)
                                    .put("lat", location.latitude)
                                    .put("lng", location.longitude)
                                save(activity, places(activity) + place)
                                register(activity)
                                result.success(null)
                            }
                        }
                        .addOnFailureListener {
                            result.error("location", "Gagal membaca lokasi.", null)
                        }
                }
            }
            else -> result.notImplemented()
        }
    }
}
