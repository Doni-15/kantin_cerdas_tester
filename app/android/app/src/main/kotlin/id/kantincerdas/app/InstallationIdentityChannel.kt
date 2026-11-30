package id.kantincerdas.app

import android.content.Context
import android.util.AtomicFile
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec
import java.io.File
import java.io.FileNotFoundException
import java.io.IOException
import java.util.UUID

/** Persists a random identifier for this installation outside Android backups. */
internal object InstallationIdentityChannel {
    private const val channelName = "id.kantincerdas.app/installation_identity"
    private const val fileName = "kc_push_installation_id"
    private val validIdentity =
        Regex("android-[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}")

    fun attach(context: Context, messenger: BinaryMessenger) {
        val taskQueue = messenger.makeBackgroundTaskQueue()
        MethodChannel(messenger, channelName, StandardMethodCodec.INSTANCE, taskQueue)
            .setMethodCallHandler { call, result ->
                if (call.method != "readOrCreate") {
                    result.notImplemented()
                } else {
                    try {
                        result.success(readOrCreate(context))
                    } catch (_: IOException) {
                        result.error("INSTALLATION_ID_UNAVAILABLE", null, null)
                    } catch (_: SecurityException) {
                        result.error("INSTALLATION_ID_UNAVAILABLE", null, null)
                    }
                }
            }
    }

    @Synchronized
    @Throws(IOException::class)
    private fun readOrCreate(context: Context): String {
        val identityFile = AtomicFile(File(context.noBackupFilesDir, fileName))
        try {
            val identity = read(identityFile)
            if (!validIdentity.matches(identity)) {
                throw IOException("Invalid stored installation identity.")
            }
            return identity
        } catch (error: FileNotFoundException) {
            if (identityFile.baseFile.exists()) throw error
        }

        val identity = "android-${UUID.randomUUID()}"
        val output = identityFile.startWrite()
        try {
            output.write(identity.toByteArray(Charsets.US_ASCII))
            identityFile.finishWrite(output)
        } catch (error: IOException) {
            identityFile.failWrite(output)
            throw error
        }

        if (read(identityFile) != identity) {
            throw IOException("Unable to persist installation identity.")
        }
        return identity
    }

    private fun read(file: AtomicFile): String =
        file.openRead().bufferedReader(Charsets.US_ASCII).use { it.readText() }
}
