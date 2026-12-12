package com.example.keuangan

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.google.android.gms.location.GeofencingEvent

class PlaceReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_BOOT_COMPLETED ||
            intent.action == Intent.ACTION_MY_PACKAGE_REPLACED
        ) {
            PlaceReminder.register(context)
            return
        }
        val event = GeofencingEvent.fromIntent(intent) ?: return
        if (event.hasError()) return
        event.triggeringGeofences?.forEach { PlaceReminder.notify(context, it.requestId) }
    }
}
