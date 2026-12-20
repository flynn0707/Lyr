package app.lyr.player

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.os.Build

/**
 * Receives the result of a PackageInstaller session commit.
 *
 * Android does not open the install confirmation on its own: when the user
 * must approve the update, the system sends [PackageInstaller.STATUS_PENDING_USER_ACTION]
 * with the confirmation activity in [Intent.EXTRA_INTENT], and the app has to
 * launch it. Without this the session stays committed and pending forever.
 */
class ApkInstallReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != ACTION_INSTALL_STATUS) return
        val status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)
        if (status == PackageInstaller.STATUS_PENDING_USER_ACTION) {
            val confirmIntent = confirmationIntent(intent) ?: return
            confirmIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            try {
                context.startActivity(confirmIntent)
            } catch (_: Exception) {
                // Nothing else to do here; the installed version stays intact.
            }
        }
        // STATUS_SUCCESS replaces this process with the updated app; failure
        // statuses leave the installed version untouched.
    }

    private fun confirmationIntent(intent: Intent): Intent? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(Intent.EXTRA_INTENT, Intent::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableExtra(Intent.EXTRA_INTENT)
        }

    companion object {
        const val ACTION_INSTALL_STATUS = "app.lyr.player.INSTALL_STATUS"
    }
}
