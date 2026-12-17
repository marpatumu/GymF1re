import Compression
import CoreGraphics
import CoreText
import Foundation

enum SharePosterFontID: String, CaseIterable {
    case hanB = "HanB"
    case han = "Han"
    case song = "Song"
    case songB = "SongB"
    case interI = "InterI"
    case mono = "Mono"
    case dmi = "DMi"
    case space = "Space"
    case oswald = "Oswald"
    case barlowI = "BarlowI"
    case bodoni = "Bodoni"
    case bodoniI = "BodoniI"
    case caveat = "Caveat"

    var isSerifFallback: Bool {
        self == .song || self == .songB
    }

    var isBoldFallback: Bool {
        switch self {
        case .han, .song, .mono: false
        default: true
        }
    }

    var supplementAssetName: String? {
        switch self {
        case .han: "HanExt"
        case .hanB: "HanBExt"
        case .song: "SongExt"
        case .songB: "SongBExt"
        default: nil
        }
    }
}

/// Decodes bundled WOFF 1.0 font files verbatim into CoreText fonts with CJK supplement & system fallbacks.
final class SharePosterFontLibrary {
    static let shared = SharePosterFontLibrary()
    static let measureEm: CGFloat = 200.0

    private let lock = NSLock()
    private var primaryFonts: [SharePosterFontID: CTFont] = [:]
    private var supplementFonts: [SharePosterFontID: CTFont] = [:]
    private var loadedSupplements = Set<SharePosterFontID>()
    private var fallbackChains: [SharePosterFontID: [CTFont]] = [:]

    private init() {}

    func primaryFont(for id: SharePosterFontID) -> CTFont {
        lock.lock()
        defer { lock.unlock() }
        if let cached = primaryFonts[id] { return cached }
        let loaded = loadWOFFFont(named: id.rawValue) ?? makeSystemFallback(for: id).first!
        primaryFonts[id] = loaded
        return loaded
    }

    func supplementFont(for id: SharePosterFontID) -> CTFont? {
        guard let extName = id.supplementAssetName else { return nil }
        lock.lock()
        defer { lock.unlock() }
        if loadedSupplements.contains(id) { return supplementFonts[id] }
        loadedSupplements.insert(id)
        if let loaded = loadWOFFFont(named: extName) {
            supplementFonts[id] = loaded
            return loaded
        }
        return nil
    }

    func fallbackFonts(for id: SharePosterFontID) -> [CTFont] {
        lock.lock()
        defer { lock.unlock() }
        if let cached = fallbackChains[id] { return cached }
        let chain = makeSystemFallback(for: id)
        fallbackChains[id] = chain
        return chain
    }

    /// Resolves a single Swift Character to the exact CTFont and glyph ID:
    /// 1) Original design-pack WOFF subset (100% verbatim for the 409 base glyphs)
    /// 2) Matching Noto Sans/Serif SC WOFF supplement (covers all 101 catalog exercises & UI)
    /// 3) System CJK fallback (`STSongti-SC` / `PingFangSC`) for arbitrary custom text
    func resolveGlyph(for character: Character, fontID: SharePosterFontID) -> (font: CTFont, glyph: CGGlyph)? {
        let primary = primaryFont(for: fontID)
        if let g = lookupGlyph(for: character, in: primary) {
            return (primary, g)
        }
        if let ext = supplementFont(for: fontID), let g = lookupGlyph(for: character, in: ext) {
            return (ext, g)
        }
        // For Latin display fonts, try bundled HanB + HanBExt before system fallback
        if fontID != .hanB && fontID != .han && fontID != .song && fontID != .songB {
            let hanB = primaryFont(for: .hanB)
            if let g = lookupGlyph(for: character, in: hanB) {
                return (hanB, g)
            }
            if let hanBExt = supplementFont(for: .hanB), let g = lookupGlyph(for: character, in: hanBExt) {
                return (hanBExt, g)
            }
        }
        for fb in fallbackFonts(for: fontID) {
            if let g = lookupGlyph(for: character, in: fb) {
                return (fb, g)
            }
        }
        let str = String(character) as CFString
        let dynamic = CTFontCreateForString(primary, str, CFRange(location: 0, length: CFStringGetLength(str)))
        if let g = lookupGlyph(for: character, in: dynamic) {
            return (dynamic, g)
        }
        return nil
    }

    private func lookupGlyph(for character: Character, in font: CTFont) -> CGGlyph? {
        let utf16 = Array(String(character).utf16)
        guard !utf16.isEmpty else { return nil }
        var glyphs = [CGGlyph](repeating: 0, count: utf16.count)
        let ok = CTFontGetGlyphsForCharacters(font, utf16, &glyphs, utf16.count)
        guard ok, glyphs[0] != 0 else { return nil }
        return glyphs[0]
    }

    private func makeSystemFallback(for id: SharePosterFontID) -> [CTFont] {
        let names: [String]
        if id.isSerifFallback {
            names = id.isBoldFallback
                ? ["STSongti-SC-Bold", "SongtiSC-Bold", "STSongti-SC-Regular", "PingFangSC-Semibold"]
                : ["STSongti-SC-Regular", "SongtiSC-Regular", "PingFangSC-Regular"]
        } else {
            names = id.isBoldFallback
                ? ["PingFangSC-Semibold", "PingFangSC-Medium", "STHeitiSC-Medium"]
                : ["PingFangSC-Regular", "STHeitiSC-Light"]
        }
        var result: [CTFont] = []
        for name in names {
            let f = CTFontCreateWithName(name as CFString, Self.measureEm, nil)
            result.append(f)
        }
        if result.isEmpty {
            result.append(CTFontCreateUIFontForLanguage(.system, Self.measureEm, nil)!)
        }
        return result
    }

    private func loadWOFFFont(named name: String) -> CTFont? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "woff"),
              let woffData = try? Data(contentsOf: url),
              let sfnt = Self.unpackWOFF(woffData),
              let provider = CGDataProvider(data: sfnt as CFData),
              let cgFont = CGFont(provider) else {
            return nil
        }
        return CTFontCreateWithGraphicsFont(cgFont, Self.measureEm, nil, nil)
    }

    /// Unpacks a standard WOFF 1.0 container (RFC 1950 zlib-compressed SFNT tables) into raw TTF/OTF bytes.
    static func unpackWOFF(_ data: Data) -> Data? {
        let bytes = [UInt8](data)
        guard bytes.count >= 44 else { return nil }
        let sig = readU32(bytes, 0)
        guard sig == 0x774F4646 else { return nil } // "wOFF"
        let flavor = readU32(bytes, 4)
        let numTables = readU16(bytes, 12)
        guard numTables > 0, bytes.count >= 44 + Int(numTables) * 20 else { return nil }

        struct TableEntry {
            let tag: UInt32
            let checksum: UInt32
            let body: [UInt8]
        }

        var entries: [TableEntry] = []
        entries.reserveCapacity(Int(numTables))

        for i in 0..<Int(numTables) {
            let pos = 44 + i * 20
            let tag = readU32(bytes, pos)
            let offset = Int(readU32(bytes, pos + 4))
            let compLen = Int(readU32(bytes, pos + 8))
            let origLen = Int(readU32(bytes, pos + 12))
            let origChecksum = readU32(bytes, pos + 16)
            guard offset >= 44, compLen > 0, origLen > 0, offset + compLen <= bytes.count else { return nil }

            let body: [UInt8]
            if compLen < origLen {
                // Standard WOFF 1.0 uses RFC 1950 zlib stream (2-byte header + raw deflate + 4-byte Adler32)
                guard compLen > 6 else { return nil }
                let rawStart = offset + 2
                let rawLen = compLen - 6
                var dst = [UInt8](repeating: 0, count: origLen)
                let decoded = bytes.withUnsafeBufferPointer { srcBuf -> Int in
                    dst.withUnsafeMutableBufferPointer { dstBuf -> Int in
                        compression_decode_buffer(
                            dstBuf.baseAddress!,
                            origLen,
                            srcBuf.baseAddress! + rawStart,
                            rawLen,
                            nil,
                            COMPRESSION_ZLIB
                        )
                    }
                }
                guard decoded == origLen else { return nil }
                body = dst
            } else {
                body = Array(bytes[offset..<(offset + origLen)])
            }
            entries.append(TableEntry(tag: tag, checksum: origChecksum, body: body))
        }

        var maxPow2: UInt16 = 1
        var entrySelector: UInt16 = 0
        while maxPow2 * 2 <= numTables {
            maxPow2 *= 2
            entrySelector += 1
        }
        let searchRange = maxPow2 * 16
        let rangeShift = numTables * 16 - searchRange

        var out = Data()
        out.reserveCapacity(12 + Int(numTables) * 16 + entries.reduce(0) { $0 + $1.body.count + 4 })
        appendU32(&out, flavor)
        appendU16(&out, numTables)
        appendU16(&out, searchRange)
        appendU16(&out, entrySelector)
        appendU16(&out, rangeShift)

        var dataOffset = UInt32(12 + Int(numTables) * 16)
        var bodies = Data()
        for entry in entries {
            appendU32(&out, entry.tag)
            appendU32(&out, entry.checksum)
            appendU32(&out, dataOffset)
            appendU32(&out, UInt32(entry.body.count))

            bodies.append(contentsOf: entry.body)
            let pad = (4 - (entry.body.count % 4)) % 4
            if pad > 0 {
                bodies.append(contentsOf: repeatElement(UInt8(0), count: pad))
            }
            dataOffset += UInt32(entry.body.count + pad)
        }
        out.append(bodies)
        return out
    }

    private static func readU32(_ bytes: [UInt8], _ offset: Int) -> UInt32 {
        (UInt32(bytes[offset]) << 24)
            | (UInt32(bytes[offset + 1]) << 16)
            | (UInt32(bytes[offset + 2]) << 8)
            | UInt32(bytes[offset + 3])
    }

    private static func readU16(_ bytes: [UInt8], _ offset: Int) -> UInt16 {
        (UInt16(bytes[offset]) << 8) | UInt16(bytes[offset + 1])
    }

    private static func appendU32(_ data: inout Data, _ v: UInt32) {
        data.append(UInt8((v >> 24) & 0xFF))
        data.append(UInt8((v >> 16) & 0xFF))
        data.append(UInt8((v >> 8) & 0xFF))
        data.append(UInt8(v & 0xFF))
    }

    private static func appendU16(_ data: inout Data, _ v: UInt16) {
        data.append(UInt8((v >> 8) & 0xFF))
        data.append(UInt8(v & 0xFF))
    }
}
