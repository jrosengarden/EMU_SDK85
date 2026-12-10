import Foundation

// Two-pass Intel 8085 assembler.
//
// Source format (Intel style, case-insensitive):
//   [label[:]]  mnemonic  operand[,operand]  [; comment]
// A label starts in column 1 (colon optional) or is indented and ends with
// a colon. Directives: ORG, EQU, SET (or =), DB, DW, DS, END.
// Numbers: 1234 or 1234D decimal, 0FFH or 0x0FF or $FF hex, 1010B binary,
// 17O or 17Q octal, 'A' or 'AB' characters. $ alone is the location counter.
// Operators, lowest precedence first: | OR ^ XOR, & AND, << SHL >> SHR,
// + -, * / % MOD, unary - + ~ NOT HIGH LOW.
//
// The emulator's CPU is a Z80, so RIM and SIM assemble but do not behave as
// on an 8085: the assembler warns when they are used.

struct AsmMessage {
    enum Kind { case error, warning }
    let kind: Kind
    let line: Int           // 1-based source line number
    let text: String
}

// A contiguous run of assembled bytes starting at `address`.
struct AsmBlock {
    let address: Int
    var bytes: [UInt8]
}

struct AsmResult {
    let blocks: [AsmBlock]          // sorted by address, merged when adjacent
    let messages: [AsmMessage]
    let listing: String
    let symbols: [(name: String, value: Int)]   // in order of definition
    let entryPoint: Int?            // operand of END, if given

    var errorCount: Int { messages.filter { $0.kind == .error }.count }
    var warningCount: Int { messages.filter { $0.kind == .warning }.count }

    // Intel HEX text: 16-byte data records, then the end-of-file record.
    // As in Intel's 8-bit format, the end record's address field holds
    // the start address (the END operand), or 0000 when there is none.
    func intelHex() -> String {
        var out = ""
        for block in blocks {
            var offset = 0
            while offset < block.bytes.count {
                let count = min(16, block.bytes.count - offset)
                let address = block.address + offset
                var record: [UInt8] = [UInt8(count),
                                       UInt8((address >> 8) & 0xFF),
                                       UInt8(address & 0xFF), 0]
                record += block.bytes[offset..<offset + count]
                let sum = record.reduce(UInt8(0)) { $0 &+ $1 }
                record.append(0 &- sum)
                out += ":" + record.map { String(format: "%02X", $0) }.joined()
                out += "\n"
                offset += count
            }
        }
        let start = (entryPoint ?? 0) & 0xFFFF
        let end: [UInt8] = [0, UInt8(start >> 8), UInt8(start & 0xFF), 1]
        let sum = end.reduce(UInt8(0)) { $0 &+ $1 }
        return out + ":" + (end + [0 &- sum]).map { String(format: "%02X", $0) }.joined() + "\n"
    }
}

final class Assembler8085 {

    static func assemble(_ source: String) -> AsmResult {
        Assembler8085(source: source).run()
    }

    // MARK: - Instruction set

    private enum Form {
        case implied(UInt8)          // no operands
        case mov                     // MOV r,r
        case regDest(UInt8)          // base + r<<3   (INR, DCR)
        case regSource(UInt8)        // base + r      (ADD ... CMP)
        case mvi                     // MVI r,byte
        case imm8(UInt8)             // opcode, byte
        case addr16(UInt8)           // opcode, word
        case lxi                     // LXI rp,word
        case pairSP(UInt8)           // base + rp<<4, rp in B D H SP
        case pairPSW(UInt8)          // base + rp<<4, rp in B D H PSW
        case pairBD(UInt8)           // base + rp<<4, rp in B D
        case rst                     // RST 0-7

        var size: Int {
            switch self {
            case .implied, .mov, .regDest, .regSource, .pairSP, .pairPSW,
                 .pairBD, .rst:
                return 1
            case .mvi, .imm8:
                return 2
            case .addr16, .lxi:
                return 3
            }
        }

        var operandCount: Int {
            switch self {
            case .implied: return 0
            case .mov, .mvi, .lxi: return 2
            default: return 1
            }
        }
    }

    private static let instructions: [String: Form] = {
        var t: [String: Form] = [
            "NOP": .implied(0x00), "HLT": .implied(0x76),
            "RLC": .implied(0x07), "RRC": .implied(0x0F),
            "RAL": .implied(0x17), "RAR": .implied(0x1F),
            "DAA": .implied(0x27), "CMA": .implied(0x2F),
            "STC": .implied(0x37), "CMC": .implied(0x3F),
            "RET": .implied(0xC9), "XCHG": .implied(0xEB),
            "XTHL": .implied(0xE3), "SPHL": .implied(0xF9),
            "PCHL": .implied(0xE9), "DI": .implied(0xF3),
            "EI": .implied(0xFB), "RIM": .implied(0x20),
            "SIM": .implied(0x30),
            "MOV": .mov, "MVI": .mvi, "LXI": .lxi, "RST": .rst,
            "INR": .regDest(0x04), "DCR": .regDest(0x05),
            "ADD": .regSource(0x80), "ADC": .regSource(0x88),
            "SUB": .regSource(0x90), "SBB": .regSource(0x98),
            "ANA": .regSource(0xA0), "XRA": .regSource(0xA8),
            "ORA": .regSource(0xB0), "CMP": .regSource(0xB8),
            "ADI": .imm8(0xC6), "ACI": .imm8(0xCE),
            "SUI": .imm8(0xD6), "SBI": .imm8(0xDE),
            "ANI": .imm8(0xE6), "XRI": .imm8(0xEE),
            "ORI": .imm8(0xF6), "CPI": .imm8(0xFE),
            "IN": .imm8(0xDB), "OUT": .imm8(0xD3),
            "LDA": .addr16(0x3A), "STA": .addr16(0x32),
            "LHLD": .addr16(0x2A), "SHLD": .addr16(0x22),
            "JMP": .addr16(0xC3), "CALL": .addr16(0xCD),
            "DAD": .pairSP(0x09), "INX": .pairSP(0x03),
            "DCX": .pairSP(0x0B),
            "PUSH": .pairPSW(0xC5), "POP": .pairPSW(0xC1),
            "LDAX": .pairBD(0x0A), "STAX": .pairBD(0x02),
        ]
        // Condition codes in opcode bits 5-3.
        let conditions = ["NZ", "Z", "NC", "C", "PO", "PE", "P", "M"]
        for (n, cc) in conditions.enumerated() {
            let bits = UInt8(n << 3)
            t["R" + cc] = .implied(0xC0 | bits)
            t["J" + cc] = .addr16(0xC2 | bits)
            t["C" + cc] = .addr16(0xC4 | bits)
        }
        return t
    }()

    private static let directives: Set<String> =
        ["ORG", "EQU", "SET", "=", "DB", "DW", "DS", "END"]

    private static let registers: [String: Int] =
        ["B": 0, "C": 1, "D": 2, "E": 3, "H": 4, "L": 5, "M": 6, "A": 7]

    // MARK: - State

    private struct Symbol {
        enum Kind { case label, equ, set }
        var value: Int
        var kind: Kind
    }

    private struct ListedLine {
        var address: Int?
        var bytes: [UInt8] = []
        var shownValue: Int?        // EQU / SET / ORG value, shown as (xxxx)
        var reserved: Int?          // DS count
        var messages: [AsmMessage] = []
    }

    private let lines: [String]
    private var symbols: [String: Symbol] = [:]
    private var previousSymbols: [String: Symbol] = [:]
    private var symbolOrder: [String] = []
    private var displayName: [String: String] = [:]
    private var pc = 0
    private var finalPass = false
    private var unresolved = false
    private var memory: [Int: UInt8] = [:]
    private var listed: [ListedLine] = []
    private var current = ListedLine()
    private var entryPoint: Int?

    private init(source: String) {
        var text = source.replacingOccurrences(of: "\r\n", with: "\n")
        text = text.replacingOccurrences(of: "\r", with: "\n")
        var split = text.components(separatedBy: "\n")
        if text.hasSuffix("\n") { split.removeLast() }
        lines = split
    }

    // MARK: - Passes

    private func run() -> AsmResult {
        // Sizing passes resolve forward references used by EQU, ORG and DS;
        // repeat until every symbol value is stable.
        for _ in 0..<8 {
            previousSymbols = symbols
            pass()
            let stable = symbols.mapValues { $0.value }
                == previousSymbols.mapValues { $0.value }
            if stable && !unresolved { break }
        }
        previousSymbols = symbols
        finalPass = true
        pass()
        return makeResult()
    }

    private func pass() {
        symbols = [:]
        symbolOrder = []
        displayName = [:]
        pc = 0
        unresolved = false
        memory = [:]
        listed = []
        entryPoint = nil
        var ended = false
        for (index, line) in lines.enumerated() {
            current = ListedLine()
            if !ended {
                ended = assembleLine(line, number: index + 1)
            }
            listed.append(current)
        }
    }

    // Returns true when the line is END.
    private func assembleLine(_ line: String, number: Int) -> Bool {
        let fields = Self.parseFields(line)
        if let error = fields.error {
            report(.error, error, number)
            return false
        }
        guard let op = fields.op else {
            if let label = fields.label { define(label, pc, .label, number) }
            return false
        }

        if Self.directives.contains(op) {
            return directive(op, fields, number)
        }

        if let label = fields.label { define(label, pc, .label, number) }

        guard let form = Self.instructions[op] else {
            report(.error, "unknown instruction '\(op)'", number)
            return false
        }
        if op == "RIM" || op == "SIM" {
            let z80 = op == "RIM" ? "JR NZ" : "JR NC"
            report(.warning, "\(op) is not supported by the emulator's Z80 "
                   + "core; it runs as \(z80)", number)
        }
        let start = pc
        if fields.operands.count != form.operandCount {
            report(.error, "\(op) needs \(form.operandCount) operand"
                   + (form.operandCount == 1 ? "" : "s"), number)
            pc += form.size
            return false
        }
        if !finalPass {
            pc += form.size
            return false
        }
        do {
            emit(try encode(form, fields.operands), at: start, number)
        } catch {
            report(.error, message(for: error), number)
            pc = start + form.size
        }
        return false
    }

    private func encode(_ form: Form, _ operands: [String]) throws -> [UInt8] {
        switch form {
        case .implied(let code):
            return [code]
        case .mov:
            let dst = try register(operands[0])
            let src = try register(operands[1])
            if dst == 6 && src == 6 {
                throw AsmError.invalid("MOV M,M is not an instruction (it is HLT)")
            }
            return [UInt8(0x40 | dst << 3 | src)]
        case .regDest(let base):
            return [base | UInt8(try register(operands[0]) << 3)]
        case .regSource(let base):
            return [base | UInt8(try register(operands[0]))]
        case .mvi:
            let r = try register(operands[0])
            return [UInt8(0x06 | r << 3), try byte(operands[1])]
        case .imm8(let code):
            return [code, try byte(operands[0])]
        case .addr16(let code):
            let w = try word(operands[0])
            return [code, UInt8(w & 0xFF), UInt8(w >> 8)]
        case .lxi:
            let rp = try pair(operands[0], ["B", "D", "H", "SP"])
            let w = try word(operands[1])
            return [UInt8(0x01 | rp << 4), UInt8(w & 0xFF), UInt8(w >> 8)]
        case .pairSP(let base):
            return [base | UInt8(try pair(operands[0], ["B", "D", "H", "SP"]) << 4)]
        case .pairPSW(let base):
            return [base | UInt8(try pair(operands[0], ["B", "D", "H", "PSW"]) << 4)]
        case .pairBD(let base):
            return [base | UInt8(try pair(operands[0], ["B", "D"]) << 4)]
        case .rst:
            let n = try evaluate(operands[0])
            guard (0...7).contains(n) else {
                throw AsmError.invalid("RST number must be 0 to 7")
            }
            return [UInt8(0xC7 | n << 3)]
        }
    }

    // Returns true for END.
    private func directive(_ op: String, _ fields: Fields, _ number: Int) -> Bool {
        let operands = fields.operands
        switch op {
        case "EQU", "SET", "=":
            guard let label = fields.label else {
                report(.error, "\(op) needs a name", number)
                return false
            }
            guard operands.count == 1 else {
                report(.error, "\(op) needs one value", number)
                return false
            }
            guard let value = resolve(operands[0], number) else { return false }
            current.shownValue = value
            define(label, value, op == "EQU" ? .equ : .set, number)

        case "ORG":
            guard operands.count == 1 else {
                report(.error, "ORG needs one address", number)
                return false
            }
            if let value = resolve(operands[0], number) {
                if (0...0xFFFF).contains(value) {
                    pc = value
                    current.shownValue = value
                } else {
                    report(.error, "ORG address out of range", number)
                }
            }
            if let label = fields.label { define(label, pc, .label, number) }

        case "DB":
            if let label = fields.label { define(label, pc, .label, number) }
            guard !operands.isEmpty else {
                report(.error, "DB needs at least one value", number)
                return false
            }
            let start = pc
            var bytes: [UInt8] = []
            var failed = false
            for item in operands {
                if let text = Self.wholeString(item) {
                    if text.isEmpty {
                        report(.error, "empty string in DB", number)
                        failed = true
                    }
                    bytes += text
                } else if !finalPass {
                    bytes.append(0)
                } else {
                    do { bytes.append(try byte(item)) } catch {
                        report(.error, message(for: error), number)
                        failed = true
                        bytes.append(0)
                    }
                }
            }
            if finalPass && !failed { emit(bytes, at: start, number) }
            else { pc = start + bytes.count }

        case "DW":
            if let label = fields.label { define(label, pc, .label, number) }
            guard !operands.isEmpty else {
                report(.error, "DW needs at least one value", number)
                return false
            }
            let start = pc
            var bytes: [UInt8] = []
            var failed = false
            for item in operands {
                var w = 0
                if finalPass {
                    do { w = try word(item) } catch {
                        report(.error, message(for: error), number)
                        failed = true
                    }
                }
                bytes += [UInt8(w & 0xFF), UInt8(w >> 8)]
            }
            if finalPass && !failed { emit(bytes, at: start, number) }
            else { pc = start + bytes.count }

        case "DS":
            if let label = fields.label { define(label, pc, .label, number) }
            guard operands.count == 1 else {
                report(.error, "DS needs one count", number)
                return false
            }
            if let count = resolve(operands[0], number) {
                if count < 0 || pc + count > 0x10000 {
                    report(.error, "DS count out of range", number)
                } else {
                    current.address = pc
                    current.reserved = count
                    pc += count
                }
            }

        case "END":
            if let label = fields.label { define(label, pc, .label, number) }
            if operands.count == 1, let value = resolve(operands[0], number) {
                entryPoint = value
            } else if operands.count > 1 {
                report(.error, "END takes at most one address", number)
            }
            return true

        default:
            break
        }
        return false
    }

    // MARK: - Symbols and output

    private func define(_ name: String, _ value: Int, _ kind: Symbol.Kind,
                        _ number: Int) {
        let key = name.uppercased()
        if let existing = symbols[key] {
            if kind == .set && existing.kind == .set {
                symbols[key] = Symbol(value: value, kind: .set)
            } else {
                report(.error, "'\(name)' is already defined", number)
            }
            return
        }
        symbols[key] = Symbol(value: value, kind: kind)
        if displayName[key] == nil {
            displayName[key] = name
            symbolOrder.append(key)
        }
    }

    private func emit(_ bytes: [UInt8], at start: Int, _ number: Int) {
        if start + bytes.count > 0x10000 {
            report(.error, "code runs past address FFFF", number)
        }
        var overlapped = false
        for (i, b) in bytes.enumerated() {
            let address = (start + i) & 0xFFFF
            if memory[address] != nil { overlapped = true }
            memory[address] = b
        }
        if overlapped {
            report(.warning, "overwrites code assembled earlier", number)
        }
        current.address = start
        current.bytes = bytes
        pc = start + bytes.count
    }

    private func report(_ kind: AsmMessage.Kind, _ text: String, _ number: Int) {
        guard finalPass else { return }
        current.messages.append(AsmMessage(kind: kind, line: number, text: text))
    }

    // Evaluates an expression whose value is needed to place code (EQU, ORG,
    // DS). During sizing passes an undefined symbol just marks the pass as
    // unresolved; in the final pass it is an error.
    private func resolve(_ text: String, _ number: Int) -> Int? {
        do {
            return try evaluate(text)
        } catch AsmError.undefined(let name) {
            unresolved = true
            report(.error, "'\(name)' is not defined", number)
        } catch {
            report(.error, message(for: error), number)
        }
        return nil
    }

    private func message(for error: Error) -> String {
        switch error {
        case AsmError.undefined(let name): return "'\(name)' is not defined"
        case AsmError.invalid(let text): return text
        default: return "\(error)"
        }
    }

    // MARK: - Operands

    private func evaluate(_ text: String) throws -> Int {
        var parser = ExpressionParser(Array(text), pc: pc) { [self] name in
            let key = name.uppercased()
            return (symbols[key] ?? previousSymbols[key])?.value
        }
        return try parser.parse()
    }

    private func byte(_ text: String) throws -> UInt8 {
        let v = try evaluate(text)
        guard (-256...255).contains(v) else {
            throw AsmError.invalid("value \(v) does not fit in a byte")
        }
        return UInt8(v & 0xFF)
    }

    private func word(_ text: String) throws -> Int {
        let v = try evaluate(text)
        guard (-65536...65535).contains(v) else {
            throw AsmError.invalid("value \(v) does not fit in 16 bits")
        }
        return v & 0xFFFF
    }

    private func register(_ text: String) throws -> Int {
        if let r = Self.registers[text.uppercased()] { return r }
        throw AsmError.invalid("expected a register (A B C D E H L M), "
                               + "found '\(text)'")
    }

    private func pair(_ text: String, _ names: [String]) throws -> Int {
        if let i = names.firstIndex(of: text.uppercased()) { return i }
        throw AsmError.invalid("expected register pair "
                               + names.joined(separator: ", ")
                               + ", found '\(text)'")
    }

    // MARK: - Result

    private func makeResult() -> AsmResult {
        var blocks: [AsmBlock] = []
        for address in memory.keys.sorted() {
            if let last = blocks.last,
               last.address + last.bytes.count == address {
                blocks[blocks.count - 1].bytes.append(memory[address]!)
            } else {
                blocks.append(AsmBlock(address: address, bytes: [memory[address]!]))
            }
        }
        let messages = listed.flatMap { $0.messages }
        let table = symbolOrder.compactMap { key -> (name: String, value: Int)? in
            guard let s = symbols[key] else { return nil }
            return (displayName[key] ?? key, s.value)
        }
        return AsmResult(blocks: blocks, messages: messages,
                         listing: makeListing(messages, table),
                         symbols: table, entryPoint: entryPoint)
    }

    // Listing layout follows the asm85 listings in Docs/: address, up to four
    // bytes, line number, source; further bytes on continuation lines.
    private func makeListing(_ messages: [AsmMessage],
                             _ table: [(name: String, value: Int)]) -> String {
        func hex4(_ v: Int) -> String { String(format: "%04x", v & 0xFFFF) }
        func hex2(_ b: UInt8) -> String { String(format: "%02x", b) }
        func pad(_ s: String, _ width: Int) -> String {
            s.count >= width ? s : s + String(repeating: " ", count: width - s.count)
        }

        var out = "SDK-85 Studio 8085 Assembler\n\n"
        for (i, entry) in listed.enumerated() {
            var left = ""
            if let reserved = entry.reserved, let address = entry.address {
                left = hex4(address) + " +" + hex4(reserved)
            } else if let address = entry.address, !entry.bytes.isEmpty {
                left = hex4(address) + " "
                    + entry.bytes.prefix(4).map { hex2($0) + " " }.joined()
            } else if let value = entry.shownValue {
                left = "(" + hex4(value) + ")"
            }
            out += pad(left, 18) + String(format: "%4d", i + 1) + ": "
                + lines[i] + "\n"
            var rest = Array(entry.bytes.dropFirst(4))
            while !rest.isEmpty {
                let chunk = rest.prefix(4)
                rest.removeFirst(chunk.count)
                out += "     " + chunk.map { hex2($0) }.joined(separator: " ")
                out += (chunk.count < 4 ? " " : "") + "\n"
            }
            for m in entry.messages {
                out += "*** " + (m.kind == .error ? "error" : "warning")
                    + ": " + m.text + "\n"
            }
        }
        let errors = messages.filter { $0.kind == .error }.count
        out += "\n\(lines.count) lines, \(errors) errors, "
            + "\(messages.count - errors) warnings\n\n\nSYMBOL TABLE:\n\n"
        for s in table {
            out += pad(s.name, 16) + ": " + hex4(s.value) + " (\(s.value))\n"
        }
        out += "\n\nTotal memory is \(memory.count) bytes\n"
        return out
    }

    // MARK: - Line parsing

    private struct Fields {
        var label: String?
        var op: String?
        var operands: [String] = []
        var error: String?
    }

    private static func isIdentStart(_ c: Character) -> Bool {
        (c.isASCII && c.isLetter) || c == "_" || c == "?" || c == "@" || c == "."
    }

    private static func isIdentChar(_ c: Character) -> Bool {
        isIdentStart(c) || (c.isASCII && c.isNumber)
    }

    private static func isValidName(_ s: String) -> Bool {
        guard let first = s.first, isIdentStart(first) else { return false }
        return s.allSatisfy(isIdentChar)
    }

    // Removes a ; comment, ignoring semicolons inside quotes.
    private static func stripComment(_ line: String) -> [Character] {
        var out: [Character] = []
        var quote: Character?
        for c in line {
            if let q = quote {
                if c == q { quote = nil }
            } else if c == "'" || c == "\"" {
                quote = c
            } else if c == ";" {
                break
            }
            out.append(c)
        }
        return out
    }

    private static func parseFields(_ line: String) -> Fields {
        let chars = stripComment(line)
        var i = 0
        var f = Fields()
        func isSpace(_ c: Character) -> Bool { c == " " || c == "\t" }
        func skipSpace() { while i < chars.count, isSpace(chars[i]) { i += 1 } }
        func readWord() -> String {
            let start = i
            while i < chars.count, !isSpace(chars[i]), chars[i] != ":" { i += 1 }
            return String(chars[start..<i])
        }

        // A name in column 1 is a label. Intel's rule: it needs a colon,
        // unless it names an EQU or SET symbol (checked below), so a stray
        // word typed at the start of a line is an error, not a silent label.
        var bareColumnOneName = false
        if let first = chars.first, !isSpace(first) {
            f.label = readWord()
            if i < chars.count, chars[i] == ":" {
                i += 1
            } else {
                bareColumnOneName = true
            }
        }
        skipSpace()
        var word = readWord()
        if i < chars.count, chars[i] == ":" {
            guard f.label == nil else {
                f.error = "two labels on one line"
                return f
            }
            f.label = word
            i += 1
            skipSpace()
            word = readWord()
        }
        if let label = f.label, !isValidName(label) {
            f.error = "'\(label)' is not a valid label"
            return f
        }
        let directive = word.uppercased()
        if bareColumnOneName, let label = f.label,
           !["EQU", "SET", "=", "MACRO"].contains(directive) {
            f.error = word.isEmpty
                ? "'\(label)' in column 1 needs a colon to be a label (\(label):), "
                    + "or indent it to use it as an instruction"
                : "label '\(label)' needs a colon (\(label):)"
            return f
        }
        guard !word.isEmpty else { return f }

        // An indented "NAME EQU value" names a symbol.
        if f.label == nil {
            let save = i
            skipSpace()
            let next = readWord().uppercased()
            if ["EQU", "SET", "="].contains(next) && isValidName(word) {
                f.label = word
                word = next
            } else {
                i = save
            }
        }
        f.op = word.uppercased()
        f.operands = splitOperands(Array(chars[i...]))
        return f
    }

    // Splits on commas that are outside quotes and parentheses.
    private static func splitOperands(_ chars: [Character]) -> [String] {
        var items: [String] = []
        var item = ""
        var quote: Character?
        var depth = 0
        for c in chars {
            if let q = quote {
                if c == q { quote = nil }
            } else if c == "'" || c == "\"" {
                quote = c
            } else if c == "(" {
                depth += 1
            } else if c == ")" {
                depth -= 1
            } else if c == "," && depth == 0 {
                items.append(item.trimmingCharacters(in: .whitespaces))
                item = ""
                continue
            }
            item.append(c)
        }
        let last = item.trimmingCharacters(in: .whitespaces)
        if !last.isEmpty || !items.isEmpty { items.append(last) }
        return items
    }

    // The bytes of an operand that is exactly one quoted string, else nil.
    private static func wholeString(_ item: String) -> [UInt8]? {
        let chars = Array(item)
        guard let q = chars.first, q == "'" || q == "\"" else { return nil }
        var i = 0
        guard let bytes = try? quotedBytes(chars, &i), i == chars.count else {
            return nil
        }
        return bytes
    }
}

// MARK: - Expressions

private enum AsmError: Error {
    case undefined(String)
    case invalid(String)
}

// Reads a quoted string starting at chars[i]; a doubled quote stands for
// one quote character.
private func quotedBytes(_ chars: [Character], _ i: inout Int) throws -> [UInt8] {
    let q = chars[i]
    i += 1
    var bytes: [UInt8] = []
    while true {
        guard i < chars.count else {
            throw AsmError.invalid("missing closing quote")
        }
        let c = chars[i]
        if c == q {
            if i + 1 < chars.count && chars[i + 1] == q {
                bytes.append(UInt8(ascii: q.unicodeScalars.first!))
                i += 2
                continue
            }
            i += 1
            return bytes
        }
        guard c.unicodeScalars.count == 1,
              let v = c.unicodeScalars.first?.value, v < 256 else {
            throw AsmError.invalid("character '\(c)' is not a single byte")
        }
        bytes.append(UInt8(v))
        i += 1
    }
}

private struct ExpressionParser {
    let chars: [Character]
    let pc: Int
    let lookup: (String) -> Int?
    var i = 0

    init(_ chars: [Character], pc: Int, lookup: @escaping (String) -> Int?) {
        self.chars = chars
        self.pc = pc
        self.lookup = lookup
    }

    private static let keywords: Set<String> =
        ["MOD", "SHL", "SHR", "AND", "OR", "XOR", "NOT", "HIGH", "LOW"]

    mutating func parse() throws -> Int {
        skip()
        guard i < chars.count else { throw AsmError.invalid("missing value") }
        let v = try orExpr()
        skip()
        if i < chars.count {
            throw AsmError.invalid("unexpected '\(chars[i])' in expression")
        }
        return v
    }

    private mutating func skip() {
        while i < chars.count, chars[i] == " " || chars[i] == "\t" { i += 1 }
    }

    private mutating func symbol(_ s: String) -> Bool {
        skip()
        let sc = Array(s)
        guard i + sc.count <= chars.count,
              Array(chars[i..<i + sc.count]) == sc else { return false }
        i += sc.count
        return true
    }

    private func peekWord() -> String? {
        guard i < chars.count, isStart(chars[i]) else { return nil }
        var j = i
        while j < chars.count, isPart(chars[j]) { j += 1 }
        return String(chars[i..<j])
    }

    private mutating func keyword(_ k: String) -> Bool {
        skip()
        guard let w = peekWord(), w.uppercased() == k else { return false }
        i += w.count
        return true
    }

    private func isStart(_ c: Character) -> Bool {
        (c.isASCII && c.isLetter) || c == "_" || c == "?" || c == "@" || c == "."
    }

    private func isPart(_ c: Character) -> Bool {
        isStart(c) || (c.isASCII && c.isNumber)
    }

    private mutating func orExpr() throws -> Int {
        var v = try andExpr()
        while true {
            if symbol("|") || keyword("OR") { v |= try andExpr() }
            else if symbol("^") || keyword("XOR") { v ^= try andExpr() }
            else { return v }
        }
    }

    private mutating func andExpr() throws -> Int {
        var v = try shiftExpr()
        while symbol("&") || keyword("AND") { v &= try shiftExpr() }
        return v
    }

    private mutating func shiftExpr() throws -> Int {
        var v = try addExpr()
        while true {
            if symbol("<<") || keyword("SHL") { v = v << (try addExpr() & 63) }
            else if symbol(">>") || keyword("SHR") { v = v >> (try addExpr() & 63) }
            else { return v }
        }
    }

    private mutating func addExpr() throws -> Int {
        var v = try mulExpr()
        while true {
            if symbol("+") { v += try mulExpr() }
            else if symbol("-") { v -= try mulExpr() }
            else { return v }
        }
    }

    private mutating func mulExpr() throws -> Int {
        var v = try unary()
        while true {
            if symbol("*") {
                v *= try unary()
            } else if symbol("/") {
                let d = try unary()
                guard d != 0 else { throw AsmError.invalid("division by zero") }
                v /= d
            } else if symbol("%") || keyword("MOD") {
                let d = try unary()
                guard d != 0 else { throw AsmError.invalid("division by zero") }
                v %= d
            } else {
                return v
            }
        }
    }

    private mutating func unary() throws -> Int {
        if symbol("-") { return -(try unary()) }
        if symbol("+") { return try unary() }
        if symbol("~") || keyword("NOT") { return ~(try unary()) }
        if keyword("HIGH") { return (try unary() >> 8) & 0xFF }
        if keyword("LOW") { return try unary() & 0xFF }
        return try primary()
    }

    private mutating func primary() throws -> Int {
        skip()
        guard i < chars.count else { throw AsmError.invalid("missing value") }
        let c = chars[i]
        if c == "(" {
            i += 1
            let v = try orExpr()
            guard symbol(")") else { throw AsmError.invalid("missing ')'") }
            return v
        }
        if c == "'" || c == "\"" {
            let bytes = try quotedBytes(chars, &i)
            switch bytes.count {
            case 1: return Int(bytes[0])
            case 2: return Int(bytes[0]) << 8 | Int(bytes[1])
            default:
                throw AsmError.invalid("a character value must be 1 or 2 "
                                       + "characters")
            }
        }
        if c == "$" {
            i += 1
            if i < chars.count, chars[i].isHexDigit {
                let start = i
                while i < chars.count, chars[i].isHexDigit { i += 1 }
                return Int(String(chars[start..<i]), radix: 16)!
            }
            return pc
        }
        if c.isASCII && c.isNumber {
            let start = i
            while i < chars.count, chars[i].isASCII,
                  chars[i].isLetter || chars[i].isNumber { i += 1 }
            return try number(String(chars[start..<i]))
        }
        if let w = peekWord() {
            let upper = w.uppercased()
            guard !Self.keywords.contains(upper) else {
                throw AsmError.invalid("'\(w)' is an operator, not a value")
            }
            i += w.count
            guard let v = lookup(w) else { throw AsmError.undefined(w) }
            return v
        }
        throw AsmError.invalid("unexpected '\(c)' in expression")
    }

    private func number(_ token: String) throws -> Int {
        let t = token.uppercased()
        var digits = t
        var radix = 10
        if t.hasPrefix("0X") {
            digits = String(t.dropFirst(2)); radix = 16
        } else if t.hasSuffix("H") {
            digits = String(t.dropLast()); radix = 16
        } else if t.hasSuffix("B") {
            digits = String(t.dropLast()); radix = 2
        } else if t.hasSuffix("O") || t.hasSuffix("Q") {
            digits = String(t.dropLast()); radix = 8
        } else if t.hasSuffix("D") {
            digits = String(t.dropLast())
        }
        guard !digits.isEmpty, let v = Int(digits, radix: radix) else {
            throw AsmError.invalid("'\(token)' is not a valid number")
        }
        return v
    }
}
