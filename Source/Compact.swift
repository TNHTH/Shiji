import Foundation
import TurboJPEG

// Transform only ImageIO's newly generated JPEGs. Preserve quantized coefficients,
// sampling, markers, and sequential decoding. Never recompress the source pixels.
enum CompactJPEG {
    static func encode(_ original: Data) -> Data {
        guard original.count > 1024,
              let handle = tj3InitVersion(Int32(TJINIT_TRANSFORM.rawValue), TURBOJPEG_VERSION_NUMBER) else { return original }
        defer { tj3Destroy(handle) }
        guard tj3Set(handle, Int32(TJPARAM_MAXMEMORY.rawValue), 8) == 0,
              tj3Set(handle, Int32(TJPARAM_STOPONWARNING.rawValue), 1) == 0 else { return original }
        var operation = tjtransform()
        operation.options = TJXOPT_OPTIMIZE
        var result: UnsafeMutablePointer<UInt8>?
        var size = 0
        let status = original.withUnsafeBytes { bytes in
            tj3Transform(handle, bytes.bindMemory(to: UInt8.self).baseAddress,
                         bytes.count, 1, &result, &size, &operation)
        }
        guard let buffer = result else { return original }
        guard status == 0, size > 0, size < original.count else {
            tj3Free(buffer)
            return original
        }
        return Data(bytesNoCopy:buffer, count:size, deallocator:.custom { ptr,_ in tj3Free(ptr) })
    }
}
