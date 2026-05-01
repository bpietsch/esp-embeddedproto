#include <cstring>

#include "esp_log.h"

// EmbeddedProto runtime headers (from the esp-embeddedproto component)
#include <WriteBufferFixedSize.h>
#include <ReadBufferFixedSize.h>
#include <Errors.h>

// Generated header produced by embeddedproto_generate() in CMakeLists.txt.
// The template parameter is the maximum byte length for each 'string' field.
#include "hello.h"

static const char* TAG = "ep_example";

extern "C" void app_main(void)
{
    ESP_LOGI(TAG, "EmbeddedProto example starting");

    // ------------------------------------------------------------------
    // 1. Populate a Greeting message.
    //
    //    Greeting<N> — N is the max byte length for the 'name' string field.
    // ------------------------------------------------------------------
    hello::Greeting<32> greeting;

    // FieldString::set(const char* data, uint32_t length)
    static const char kName[] = "ESP32";
    greeting.mutable_name().set(kName, sizeof(kName) - 1);
    greeting.set_count(42);

    ESP_LOGI(TAG, "TX: name=\"%s\" count=%" PRIu32,
             greeting.name(), greeting.count());

    // ------------------------------------------------------------------
    // 2. Serialize into a fixed-size write buffer.
    // ------------------------------------------------------------------
    EmbeddedProto::WriteBufferFixedSize<128> write_buf;
    auto err = greeting.serialize(write_buf);
    if (err != EmbeddedProto::Error::NO_ERRORS) {
        ESP_LOGE(TAG, "Serialize error: %d", static_cast<int>(err));
        return;
    }
    const uint32_t wire_len = write_buf.get_size();
    ESP_LOGI(TAG, "Serialized %" PRIu32 " byte(s)", wire_len);

    // ------------------------------------------------------------------
    // 3. Deserialize from a fixed-size read buffer.
    //
    //    Copy the serialized bytes into a ReadBufferFixedSize, set the
    //    byte count, then call deserialize().
    // ------------------------------------------------------------------
    EmbeddedProto::ReadBufferFixedSize<128> read_buf;
    std::memcpy(read_buf.get_data(), write_buf.get_data(), wire_len);
    read_buf.set_bytes_written(wire_len);

    hello::Greeting<32> received;
    err = received.deserialize(read_buf);
    if (err != EmbeddedProto::Error::NO_ERRORS) {
        ESP_LOGE(TAG, "Deserialize error: %d", static_cast<int>(err));
        return;
    }

    ESP_LOGI(TAG, "RX: name=\"%s\" count=%" PRIu32,
             received.name(), received.count());

    // ------------------------------------------------------------------
    // 4. Verify round-trip.
    // ------------------------------------------------------------------
    const bool ok =
        (received.count() == greeting.count()) &&
        (std::strncmp(received.name(), greeting.name(), 32) == 0);

    ESP_LOGI(TAG, "Round-trip: %s", ok ? "PASS" : "FAIL");
}
