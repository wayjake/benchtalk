package app.benchtalk.android.api

import kotlinx.serialization.KSerializer
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.builtins.MapSerializer
import kotlinx.serialization.builtins.serializer
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonDecoder
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.jsonArray
import java.time.Instant
import java.time.LocalDateTime
import java.time.OffsetDateTime
import java.time.ZoneOffset

/**
 * How the app reads the API (docs/api/v1/README.md, "Decoding"): fields it
 * doesn't know are skipped, an enum value it doesn't know becomes the
 * property's default (`Unknown`), and a missing optional field is null.
 */
val ApiJson = Json {
    ignoreUnknownKeys = true
    coerceInputValues = true
    explicitNulls = false
}

/** A list that skips the items it can't read instead of failing the whole answer. */
class LossyListSerializer<T>(private val element: KSerializer<T>) : KSerializer<List<T>> {
    private val list = ListSerializer(element)
    override val descriptor: SerialDescriptor = list.descriptor

    override fun deserialize(decoder: Decoder): List<T> {
        val json = decoder as? JsonDecoder ?: return list.deserialize(decoder)
        val array = runCatching { json.decodeJsonElement().jsonArray }.getOrElse { return emptyList() }
        return array.mapNotNull { item -> runCatching { json.json.decodeFromJsonElement(element, item) }.getOrNull() }
    }

    override fun serialize(encoder: Encoder, value: List<T>) = list.serialize(encoder, value)
}

/** `/config` features: id to on or off. A value that isn't a boolean is left out (off). */
object FeaturesSerializer : KSerializer<Map<String, Boolean>> {
    private val map = MapSerializer(String.serializer(), Boolean.serializer())
    override val descriptor: SerialDescriptor = map.descriptor

    override fun deserialize(decoder: Decoder): Map<String, Boolean> {
        val json = decoder as? JsonDecoder ?: return map.deserialize(decoder)
        val element = json.decodeJsonElement() as? JsonObject ?: return emptyMap()
        return element.mapNotNull { (id, value) ->
            (value as? JsonPrimitive)?.takeUnless { it.isString }?.booleanOrNull?.let { id to it }
        }.toMap()
    }

    override fun serialize(encoder: Encoder, value: Map<String, Boolean>) = map.serialize(encoder, value)
}

/** An object that becomes null when it can't be read, so one odd card never fails a whole message. */
class LenientSerializer<T : Any>(private val inner: KSerializer<T>) : KSerializer<T?> {
    override val descriptor: SerialDescriptor = inner.descriptor

    override fun deserialize(decoder: Decoder): T? {
        val json = decoder as? JsonDecoder ?: return inner.deserialize(decoder)
        val element = json.decodeJsonElement()
        if (element is JsonNull) return null
        return runCatching { json.json.decodeFromJsonElement(inner, element) }.getOrNull()
    }

    override fun serialize(encoder: Encoder, value: T?) {
        if (value == null) encoder.encodeNull() else inner.serialize(encoder, value)
    }
}

/**
 * The server's timestamps come in two forms: SQLite's "2026-11-28 19:05:00"
 * (UTC, no zone) and ISO 8601 with a zone. Anything else is null.
 */
object ApiTime {
    fun parse(text: String?): Instant? {
        val value = text?.trim()?.takeIf { it.isNotEmpty() } ?: return null
        runCatching { return OffsetDateTime.parse(value).toInstant() }
        runCatching { return Instant.parse(value) }
        val local = value.replace(' ', 'T')
        return runCatching { LocalDateTime.parse(local).toInstant(ZoneOffset.UTC) }.getOrNull()
    }
}
