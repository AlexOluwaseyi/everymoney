package com.everydaymo.everyday_mo

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        // Android remembers the link a widget button started the app with. If
        // the app was closed since and comes back from Recents, forget it, or
        // "New entry" would open again when nobody asked.
        val fromRecents = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        if (savedInstanceState != null || fromRecents) intent.data = null
        super.onCreate(savedInstanceState)
    }
}
