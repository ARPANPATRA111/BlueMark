package com.example.test_fl

import java.nio.ByteBuffer
import java.util.UUID
import javax.crypto.Mac
import javax.crypto.spec.SecretKeySpec

/**
 * Native mirror of `lib/services/ble_protocol.dart` (protocol v2).
 *
 * EID = HMAC-SHA256(studentKey, "BM2/eid/" + uint32_be(slot) [+ classCode])[0..13]
 * token (service UUID) = B1 4D 02 ‖ EID
 */
object BlueMarkToken {
    private val MAGIC = byteArrayOf(0xB1.toByte(), 0x4D, 0x02)
    private const val EID_LENGTH = 13
    private val EID_LABEL = "BM2/eid/".toByteArray(Charsets.UTF_8)

    /** Matches any BlueMark v2 token when combined with [SCAN_MASK]. */
    val SCAN_PREFIX: UUID = UUID.fromString("B14D0200-0000-0000-0000-000000000000")
    val SCAN_MASK: UUID = UUID.fromString("FFFFFF00-0000-0000-0000-000000000000")

    fun slotAt(epochMillis: Long, slotSeconds: Int): Long = epochMillis / (slotSeconds * 1000L)

    fun tokenBytes(studentKey: ByteArray, slot: Long, code: String? = null): ByteArray {
        val mac = Mac.getInstance("HmacSHA256")
        mac.init(SecretKeySpec(studentKey, "HmacSHA256"))
        mac.update(EID_LABEL)
        mac.update(ByteBuffer.allocate(4).putInt((slot and 0xFFFFFFFFL).toInt()).array())
        if (!code.isNullOrEmpty()) mac.update(code.toByteArray(Charsets.UTF_8))
        val digest = mac.doFinal()
        val out = ByteArray(16)
        System.arraycopy(MAGIC, 0, out, 0, MAGIC.size)
        System.arraycopy(digest, 0, out, MAGIC.size, EID_LENGTH)
        return out
    }

    fun toUuid(bytes: ByteArray): UUID {
        val buffer = ByteBuffer.wrap(bytes)
        return UUID(buffer.long, buffer.long)
    }

    fun fromUuid(uuid: UUID): ByteArray =
        ByteBuffer.allocate(16)
            .putLong(uuid.mostSignificantBits)
            .putLong(uuid.leastSignificantBits)
            .array()

    fun hasMagic(bytes: ByteArray): Boolean =
        bytes.size == 16 && bytes[0] == MAGIC[0] && bytes[1] == MAGIC[1] && bytes[2] == MAGIC[2]
}
