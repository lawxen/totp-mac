import Foundation

public enum Base32 {
    private static let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ234567")
    private static let decodeTable: [Character: UInt8] = {
        var table: [Character: UInt8] = [:]
        for (index, character) in alphabet.enumerated() {
            table[character] = UInt8(index)
        }
        return table
    }()

    /// Uppercases and removes spaces, separators and padding from a Base32
    /// secret. Returns nil when nothing remains.
    public static func normalize(_ raw: String) -> String? {
        var output = ""
        output.reserveCapacity(raw.count)
        for character in raw.uppercased() {
            switch character {
            case " ", "\t", "\n", "\r", "-", "_", "=":
                continue
            default:
                output.append(character)
            }
        }
        return output.isEmpty ? nil : output
    }

    public static func decode(_ raw: String) -> Data? {
        guard let value = normalize(raw) else { return nil }
        var buffer: UInt64 = 0
        var bitCount = 0
        var data = Data()
        data.reserveCapacity(value.count * 5 / 8)
        for character in value {
            guard let digit = decodeTable[character] else { return nil }
            buffer = (buffer << 5) | UInt64(digit)
            bitCount += 5
            if bitCount >= 8 {
                bitCount -= 8
                data.append(UInt8((buffer >> UInt64(bitCount)) & 0xFF))
                if bitCount == 0 {
                    buffer = 0
                } else {
                    buffer &= (UInt64(1) << UInt64(bitCount)) - 1
                }
            }
        }
        return data
    }

    public static func encode(_ data: Data) -> String {
        var buffer: UInt64 = 0
        var bitCount = 0
        var output = ""
        output.reserveCapacity((data.count * 8 + 4) / 5)
        for byte in data {
            buffer = (buffer << 8) | UInt64(byte)
            bitCount += 8
            while bitCount >= 5 {
                bitCount -= 5
                output.append(alphabet[Int((buffer >> UInt64(bitCount)) & 0x1F)])
            }
            if bitCount == 0 {
                buffer = 0
            } else {
                buffer &= (UInt64(1) << UInt64(bitCount)) - 1
            }
        }
        if bitCount > 0 {
            let index = Int((buffer << UInt64(5 - bitCount)) & 0x1F)
            output.append(alphabet[index])
        }
        return output
    }
}
