package com.remotecoder.remote_coder

object HidDescriptor {
    // Standard 8-byte boot-compatible keyboard input report + 1-byte LED output report.
    val KEYBOARD_REPORT_DESCRIPTOR: ByteArray = byteArrayOf(
        0x05, 0x01,       // Usage Page (Generic Desktop)
        0x09, 0x06,       // Usage (Keyboard)
        0xA1.toByte(), 0x01, // Collection (Application)
        0x05, 0x07,       //   Usage Page (Key Codes)
        0x19, 0xE0.toByte(), // Usage Minimum (224)
        0x29, 0xE7.toByte(), // Usage Maximum (231)
        0x15, 0x00,       //   Logical Minimum (0)
        0x25, 0x01,       //   Logical Maximum (1)
        0x75, 0x01,       //   Report Size (1)
        0x95.toByte(), 0x08, // Report Count (8)
        0x81.toByte(), 0x02, // Input (Data, Variable, Absolute) - Modifier byte
        0x95.toByte(), 0x01, // Report Count (1)
        0x75, 0x08,       //   Report Size (8)
        0x81.toByte(), 0x01, // Input (Constant) - Reserved byte
        0x95.toByte(), 0x05, // Report Count (5)
        0x75, 0x01,       //   Report Size (1)
        0x05, 0x08,       //   Usage Page (LEDs)
        0x19, 0x01,       //   Usage Minimum (Num Lock)
        0x29, 0x05,       //   Usage Maximum (Kana)
        0x91.toByte(), 0x02, // Output (Data, Variable, Absolute) - LED report
        0x95.toByte(), 0x01, // Report Count (1)
        0x75, 0x03,       //   Report Size (3)
        0x91.toByte(), 0x01, // Output (Constant) - LED padding
        0x95.toByte(), 0x06, // Report Count (6)
        0x75, 0x08,       //   Report Size (8)
        0x15, 0x00,       //   Logical Minimum (0)
        0x25, 0x65,       //   Logical Maximum (101)
        0x05, 0x07,       //   Usage Page (Key Codes)
        0x19, 0x00,       //   Usage Minimum (0)
        0x29, 0x65,       //   Usage Maximum (101)
        0x81.toByte(), 0x00, // Input (Data, Array) - Key array (6 bytes)
        0xC0.toByte()     // End Collection
    )
}

