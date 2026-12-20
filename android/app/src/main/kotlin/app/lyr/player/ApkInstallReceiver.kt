package app.lyr.player

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Receives the result of a PackageInstaller session commit. The system
 * installer shows its own UI; this receiver only exists so the commit has a
 * valid callback target.
 */
class ApkInstallReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        // Nothing to do: Android displays the install confirmation itself.
    }

    companion object {
        const val ACTION_INSTALL_STATUS = "app.lyr.player.INSTALL_STATUS"
    }
}
