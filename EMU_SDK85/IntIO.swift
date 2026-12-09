import SwiftUI
import z80

typealias TraceIO = (_ rdPort: Bool, _ addr: UShort, _ data: Byte) -> ()

actor IntIO: @preconcurrency IPorts {
    private var _NMI = false
    private var _INT = false
    private var _data: Byte = 0x00
    
    // Only touched from the CPU run loop: TIMER_IN each instruction, and
    // wrPort, which the Z80 core already calls synchronously through the
    // @preconcurrency conformance. reset() runs while the loop is stopped.
    // Kept off the actor so the per-instruction count costs no actor hop.
    nonisolated(unsafe) private var timer = Timer(state: .abort, value: 0, count: 0)

    private var ttyOn = false // TTY connected
    
    private var bots: UInt = 0
    private var sod: Byte = 0

    private var bits: UInt = 0
    private var sid: Byte = 0
    
    var SID: Byte {
        get { sid }
    }
    func SID(_ value: Byte) {
        sid = value
    }
    
    private var traceIO: TraceIO?
    private var circuitIO: CircuitIO!

    init(traceIO: TraceIO? = UserDefaults.traceIO, _ circuitIO: CircuitIO) {
        self.circuitIO = circuitIO
        self.traceIO = traceIO
    }
    
    func reset() {
        _NMI = false
        _INT = false
        _data = 0x00

        timer = Timer(state: .abort, value: 0, count: 0)

        ttyOn = false
        
        bots = 0
        sod = 0

        bits = 0
        sid = 0
    }

    nonisolated func TIMER_IN(pulses: UShort) -> Bool {
        timer.count(minus: pulses)
    }

    func rdPort(_ port: UShort) -> Byte {
        var data: Byte = 0
        switch port & 0xFF {
        case 0xFF:
            if SID == 0x00 && ttyOn {
                ttyOn.toggle()
            }
            if SID == 0x80 && !ttyOn {
                ttyOn.toggle()
            }
            if !ttyOn {
                break
            }
            data = SID & 0x80
            if data == 0 {
                if 8 > bits {
                    data = Byte(((UShort(SID) * 256) >> bits) & 0x80)
                    bits += 1
                } else {
                    sid |= 0x80
                    bits = 0
                }
            }
        default:
            break
        }

        traceIO?(true, port, data)
        return data
    }

    func wrPort(_ port: UShort, _ data: Byte) {
        switch port & 0xFF {
        case 0x20:
            // timer command
            switch data & 0xC0 {
            case 0x00:
                break
            case 0x40:
                timer.state(.abort)
            case 0x80:
                timer.state(.pending)
            case 0xC0:
                timer.state(.started)
            default:
                break
            }
        case 0x24:
            timer.value(LOB: data)
        case 0x25:
            timer.value(HOB: data)
        case 0xFF:
            // SOE (serial output enabled)
            if data & 0x40 == 0 {
                break
            }
            if 8 > bots {
                sod = (sod | (~data & 0x80)) >> 1
                bots += 1
            } else {
                let character = Character(UnicodeScalar(sod))
                let io: CircuitIO = circuitIO
                Task { @MainActor in io.appendSOD(character) }
                bots = 0
            }
        default:
            break
        }

        traceIO?(false, port, data)
    }

    var NMI: Bool {
        get {
            let tmp = _NMI
            _NMI = false
            return tmp
        }
    }
    func NMI( _ value: Bool) {
        _NMI = value
    }
    var INT: Bool {
        get {
            let tmp = _INT
            _INT = false
            return tmp
        }
    }
    func INT( _ value: Bool) {
        _INT = value
    }
    var data: Byte {
        get {
            let tmp = _data
            _data = 0x00
            return tmp
        }
    }
    func data( _ value: Byte) {
        _data = value
    }
}

extension IntIO {
    struct Timer {
        enum State {
            case started
            case pending
            case stopped
            case abort
        }
        
        var state: State { didSet { if state == .started { count = value } } }
        var value: UShort
        var count: UShort
        
        mutating func state(_ state: State) { self.state = state }
        mutating func value(LOB: Byte) { value = (value & 0xFF00) + LOB }
        mutating func value(HOB: Byte) { value = (value & 0x00FF) + (UShort(HOB & 0x3F) << 8) }
        mutating func count(minus: UShort) -> Bool {
            var elapsed = false
            if state == .started || state == .pending {
                for _ in 1...minus {
                    count -= 1
                    if count == 0 {
                        switch state {
                        case .started:
                            count = value
                        case .pending:
                            state = .stopped
                        default:
                            break
                        }
                        elapsed = true
                        break
                    }
                }
            }
            return elapsed
        }
    }
}
