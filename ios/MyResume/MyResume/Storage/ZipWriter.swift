import Foundation

/// 极简 ZIP 写入器：用 stored（method 0，无压缩）方式打包，纯 Foundation 实现。
/// docx / 备份包本质是 ZIP，stored 完全合法，Word 与解压工具都能打开，
/// 且避免了引入第三方压缩库。文件通常只有几十 KB，不压缩没有体积问题。
enum ZipWriter {
    struct Entry {
        let name: String
        let data: Data
        init(_ name: String, _ data: Data) { self.name = name; self.data = data }
    }

    static func archive(entries: [Entry]) -> Data {
        var out = Data()
        var central: [Data] = []

        for entry in entries {
            let nameBytes = Array(entry.name.utf8)
            let crc = crc32(entry.data)
            let size = UInt32(entry.data.count)
            let offset = UInt32(out.count)

            // --- local file header ---
            var local = Data()
            local += u32(0x04034b50)          // signature
            local += u16(20)                  // version needed
            local += u16(0)                   // flags
            local += u16(0)                   // method: stored
            local += u16(0)                   // mod time
            local += u16(0)                   // mod date
            local += u32(crc)
            local += u32(size)
            local += u32(size)
            local += u16(UInt16(nameBytes.count))
            local += u16(0)                   // extra len
            local += Data(nameBytes)
            out += local
            out += entry.data

            // --- central directory record ---
            var cen = Data()
            cen += u32(0x02014b50)            // signature
            cen += u16(20)                    // version made by
            cen += u16(20)                    // version needed
            cen += u16(0)                     // flags
            cen += u16(0)                     // method
            cen += u16(0)                     // time
            cen += u16(0)                     // date
            cen += u32(crc)
            cen += u32(size)
            cen += u32(size)
            cen += u16(UInt16(nameBytes.count))
            cen += u16(0)                     // extra
            cen += u16(0)                     // comment
            cen += u16(0)                     // disk number
            cen += u16(0)                     // internal attrs
            cen += u32(0)                     // external attrs
            cen += u32(offset)
            cen += Data(nameBytes)
            central.append(cen)
        }

        let centralOffset = UInt32(out.count)
        for record in central { out += record }
        let centralSize = UInt32(out.count) - centralOffset

        // --- end of central directory ---
        var end = Data()
        end += u32(0x06054b50)
        end += u16(0)
        end += u16(0)
        end += u16(UInt16(central.count))
        end += u16(UInt16(central.count))
        end += u32(centralSize)
        end += u32(centralOffset)
        end += u16(0)
        out += end
        return out
    }

    // MARK: - 字节工具

    private static func u16(_ value: UInt16) -> Data {
        var v = value.littleEndian
        return Data(bytes: &v, count: 2)
    }

    private static func u32(_ value: UInt32) -> Data {
        var v = value.littleEndian
        return Data(bytes: &v, count: 4)
    }

    /// CRC-32（IEEE 802.3），docx 用标准 CRC。
    private static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFFFFFF
        for byte in data {
            crc ^= UInt32(byte)
            for _ in 0..<8 {
                crc = (crc >> 1) ^ (0xEDB88320 & (0 &- (crc & 1)))
            }
        }
        return ~crc
    }
}
