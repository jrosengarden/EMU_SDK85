import Foundation

// Intel HEX reader for an 8085's 64 KB address space. Each data record
// carries its own load address, so a file can hold several separate blocks.
enum IntelHex {
    struct Block {
        let address: UInt16
        let bytes: Data
    }

    struct ParseError: Error {
        let message: String
    }

    struct Contents {
        let blocks: [Block]
        // Where the program starts, if the file says. Only used to tell
        // the user what to type after GO; the monitor owns the PC.
        let start: UInt16?

        // "2000-2045": lowest to highest loaded address.
        var range: String {
            let low = blocks.map { Int($0.address) }.min() ?? 0
            let high = blocks.map { Int($0.address) + $0.bytes.count - 1 }.max() ?? 0
            return String(format: "%04X-%04X", low, high)
        }
    }

    static func parse(_ data: Data) throws -> [Block] {
        try read(data).blocks
    }

    // Returns the data blocks in file order, adjacent records merged.
    // Record types: 00 data, 01 end of file. 02 and 04 (extended address)
    // are accepted only when they select segment 0, since anything else
    // lies beyond 64 KB. The start address comes from the end record's
    // address field (Intel 8-bit format; 0000 means none), or from a
    // 03 or 05 start record.
    static func read(_ data: Data) throws -> Contents {
        guard let text = String(data: data, encoding: .ascii) else {
            throw ParseError(message: "The file is not a text file.")
        }

        var blocks: [Block] = []
        var start: Int?
        var pending = Data()
        var sawEnd = false
        var startAddress: UInt16?

        func flush() {
            if let s = start, !pending.isEmpty {
                blocks.append(Block(address: UInt16(s), bytes: pending))
            }
            start = nil
            pending = Data()
        }

        let lines = text.split(whereSeparator: \.isNewline)
        for (index, raw) in lines.enumerated() {
            let lineNumber = index + 1
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }
            if sawEnd { break }

            guard line.first == ":" else {
                throw ParseError(message: "Line \(lineNumber) does not start with a colon.")
            }
            let hex = line.dropFirst()
            guard hex.count >= 10, hex.count % 2 == 0 else {
                throw ParseError(message: "Line \(lineNumber) is not a valid record.")
            }

            var bytes: [UInt8] = []
            var i = hex.startIndex
            while i < hex.endIndex {
                let j = hex.index(i, offsetBy: 2)
                guard let b = UInt8(hex[i..<j], radix: 16) else {
                    throw ParseError(message: "Line \(lineNumber) has a character that is not hex.")
                }
                bytes.append(b)
                i = j
            }

            let count = Int(bytes[0])
            guard bytes.count == count + 5 else {
                throw ParseError(message: "Line \(lineNumber) has the wrong length for its byte count.")
            }
            let sum = bytes.reduce(0) { ($0 + Int($1)) & 0xFF }
            guard sum == 0 else {
                throw ParseError(message: "Line \(lineNumber) has a bad checksum.")
            }

            let address = Int(bytes[1]) << 8 | Int(bytes[2])
            let payload = bytes[4..<(4 + count)]

            switch bytes[3] {
            case 0x00:
                guard address + count <= 0x10000 else {
                    throw ParseError(message: "Line \(lineNumber) runs past the end of memory.")
                }
                if let s = start, s + pending.count == address {
                    pending.append(contentsOf: payload)
                } else {
                    flush()
                    start = address
                    pending = Data(payload)
                }
            case 0x01:
                sawEnd = true
                if address != 0, startAddress == nil {
                    startAddress = UInt16(address)
                }
            case 0x02, 0x04:
                guard payload.allSatisfy({ $0 == 0 }) else {
                    throw ParseError(message: "Line \(lineNumber) addresses memory beyond 64 KB.")
                }
            case 0x03, 0x05:
                // 03: CS then IP; 05: a 32-bit address. Keep the low 16 bits.
                if count == 4 {
                    startAddress = UInt16(payload[payload.startIndex + 2]) << 8
                        | UInt16(payload[payload.startIndex + 3])
                }
            default:
                throw ParseError(message: "Line \(lineNumber) has an unknown record type.")
            }
        }
        flush()

        guard !blocks.isEmpty else {
            throw ParseError(message: "The file contains no data.")
        }
        return Contents(blocks: blocks, start: startAddress)
    }
}
