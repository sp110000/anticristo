// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Cifra y descifra la clave de las conversaciones con una que vive en el almacén de
// claves de Android y no sale de él. La usa lib/services/boveda/custodia_app_io.dart.
package net.historiasclinicas.lili

import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

private const val ALMACEN = "AndroidKeyStore"
private const val NOMBRE = "lili.boveda"

class Boveda(mensajero: BinaryMessenger) {
    init {
        MethodChannel(mensajero, "lili/boveda").setMethodCallHandler { c, r ->
            try {
                val datos = c.arguments as ByteArray
                when (c.method) {
                    "cerrar" -> r.success(cerrar(datos))
                    "abrir" -> r.success(abrir(datos))
                    else -> r.notImplemented()
                }
            } catch (e: Exception) {
                r.error("boveda", e.javaClass.simpleName, null)
            }
        }
    }

    private fun guardada(): SecretKey? =
        KeyStore.getInstance(ALMACEN).apply { load(null) }.getKey(NOMBRE, null) as SecretKey?

    private fun nueva(): SecretKey =
        KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, ALMACEN).apply {
            init(KeyGenParameterSpec.Builder(NOMBRE,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256).build())
        }.generateKey()

    private fun cerrar(datos: ByteArray): ByteArray =
        Cipher.getInstance("AES/GCM/NoPadding").run {
            init(Cipher.ENCRYPT_MODE, guardada() ?: nueva())
            iv + doFinal(datos)
        }

    private fun abrir(datos: ByteArray): ByteArray =
        Cipher.getInstance("AES/GCM/NoPadding").run {
            init(Cipher.DECRYPT_MODE, guardada() ?: error("sin clave"),
                GCMParameterSpec(128, datos, 0, 12))
            doFinal(datos, 12, datos.size - 12)
        }
}
