import Foundation

/// Minimal unsigned big integer for Diffie-Hellman modular exponentiation (odd moduli only).
struct BigUInt: Equatable {
    /// Little-endian 32-bit limbs.
    var limbs: [UInt32]

    init(limbs: [UInt32]) {
        var l = limbs
        while l.count > 1, l.last == 0 { l.removeLast() }
        self.limbs = l.isEmpty ? [0] : l
    }

    init(_ value: UInt32) { self.init(limbs: [value]) }

    init(bigEndian data: Data) {
        let bytes = [UInt8](data)
        var limbs: [UInt32] = []
        var index = bytes.count
        while index > 0 {
            let start = max(0, index - 4)
            var limb: UInt32 = 0
            for byte in bytes[start..<index] { limb = (limb << 8) | UInt32(byte) }
            limbs.append(limb)
            index = start
        }
        self.init(limbs: limbs)
    }

    init?(hex: String) {
        let clean = hex.filter { !$0.isWhitespace }
        guard clean.count % 2 == 0 || true else { return nil }
        let padded = clean.count % 2 == 1 ? "0" + clean : clean
        var data = Data()
        var idx = padded.startIndex
        while idx < padded.endIndex {
            let next = padded.index(idx, offsetBy: 2)
            guard let byte = UInt8(padded[idx..<next], radix: 16) else { return nil }
            data.append(byte)
            idx = next
        }
        self.init(bigEndian: data)
    }

    var bitWidth: Int {
        guard let top = limbs.last, top != 0 else { return 0 }
        return (limbs.count - 1) * 32 + (32 - top.leadingZeroBitCount)
    }

    func bit(_ i: Int) -> Bool {
        let limb = i / 32
        guard limb < limbs.count else { return false }
        return (limbs[limb] >> UInt32(i % 32)) & 1 == 1
    }

    /// Fixed-width big-endian encoding (truncates high bytes if `count` is too small).
    func bigEndianBytes(count: Int) -> Data {
        var out = [UInt8](repeating: 0, count: count)
        for i in 0..<count {
            let limb = i / 4
            guard limb < limbs.count else { break }
            out[count - 1 - i] = UInt8(truncatingIfNeeded: limbs[limb] >> UInt32((i % 4) * 8))
        }
        return Data(out)
    }

    static func compare(_ a: [UInt32], _ b: [UInt32]) -> Int {
        let n = max(a.count, b.count)
        for i in stride(from: n - 1, through: 0, by: -1) {
            let x = i < a.count ? a[i] : 0
            let y = i < b.count ? b[i] : 0
            if x != y { return x < y ? -1 : 1 }
        }
        return 0
    }

    /// a -= b in place (requires a >= b), widths equal to a.count.
    static func subtract(_ a: inout [UInt32], _ b: [UInt32]) {
        var borrow: Int64 = 0
        for i in 0..<a.count {
            var d = Int64(a[i]) - Int64(i < b.count ? b[i] : 0) - borrow
            if d < 0 { d += 1 << 32; borrow = 1 } else { borrow = 0 }
            a[i] = UInt32(d)
        }
    }

    /// (base ^ exponent) mod modulus using Montgomery multiplication. `modulus` must be odd.
    static func modPow(_ base: BigUInt, _ exponent: BigUInt, _ modulus: BigUInt) -> BigUInt {
        let n = modulus.limbs.count
        let m = modulus.limbs
        precondition(m[0] & 1 == 1, "modulus must be odd")

        var inv: UInt32 = 1
        for _ in 0..<5 { inv = inv &* (2 &- m[0] &* inv) }
        let n0inv = 0 &- inv

        func montMul(_ a: [UInt32], _ b: [UInt32]) -> [UInt32] {
            var t = [UInt32](repeating: 0, count: n + 2)
            for i in 0..<n {
                var carry: UInt64 = 0
                let bi = UInt64(b[i])
                for j in 0..<n {
                    let s = UInt64(t[j]) + UInt64(a[j]) * bi + carry
                    t[j] = UInt32(truncatingIfNeeded: s)
                    carry = s >> 32
                }
                var s = UInt64(t[n]) + carry
                t[n] = UInt32(truncatingIfNeeded: s)
                t[n + 1] = UInt32(s >> 32)

                let q = UInt64(t[0] &* n0inv)
                s = UInt64(t[0]) + q * UInt64(m[0])
                carry = s >> 32
                for j in 1..<n {
                    s = UInt64(t[j]) + q * UInt64(m[j]) + carry
                    t[j - 1] = UInt32(truncatingIfNeeded: s)
                    carry = s >> 32
                }
                s = UInt64(t[n]) + carry
                t[n - 1] = UInt32(truncatingIfNeeded: s)
                t[n] = t[n + 1] &+ UInt32(s >> 32)
                t[n + 1] = 0
            }
            var result = Array(t[0..<n])
            if t[n] != 0 || compare(result, m) >= 0 { subtract(&result, m) }
            return result
        }

        // R^2 mod m by repeated doubling of 1.
        var r2 = [UInt32](repeating: 0, count: n)
        r2[0] = 1
        for _ in 0..<(64 * n) {
            var carry: UInt32 = 0
            for i in 0..<n {
                let v = r2[i]
                r2[i] = (v << 1) | carry
                carry = v >> 31
            }
            if carry != 0 || compare(r2, m) >= 0 { subtract(&r2, m) }
        }

        var b = base.limbs
        if b.count > n || compare(b, m) >= 0 {
            // Reduce base by simple repeated subtraction is too slow; only small bases or < m are supported.
            precondition(b.count <= n, "base too large")
            while compare(b, m) >= 0 { var x = b + [UInt32](repeating: 0, count: max(0, n - b.count)); subtract(&x, m); b = x }
        }
        b += [UInt32](repeating: 0, count: n - b.count)

        var one = [UInt32](repeating: 0, count: n)
        one[0] = 1
        let baseM = montMul(b, r2)
        var acc = montMul(one, r2)
        for i in stride(from: exponent.bitWidth - 1, through: 0, by: -1) {
            acc = montMul(acc, acc)
            if exponent.bit(i) { acc = montMul(acc, baseM) }
        }
        return BigUInt(limbs: montMul(acc, one))
    }
}
