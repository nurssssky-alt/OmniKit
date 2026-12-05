import Foundation

@_silgen_name("swift_getTypeByMangledNameInContext")
func original(_ name: UnsafePointer<UInt8>, _ length: Int, _ context: UnsafeRawPointer?, _ arguments: UnsafeRawPointer?) -> UnsafeRawPointer?

@_silgen_name("swift_getTypeByMangledNameInContext2")
func candidate(_ name: UnsafePointer<UInt8>, _ length: Int, _ context: UnsafeRawPointer?, _ arguments: UnsafeRawPointer?) -> UnsafeRawPointer?

struct MetadataProbe<T> { let value: T }

let metadata = unsafeBitCast(MetadataProbe<Int>.self, to: UnsafePointer<UnsafeRawPointer>.self)
let descriptor = metadata[1]
let arguments = UnsafeRawPointer(metadata.advanced(by: 2))
let intMetadata = unsafeBitCast(Int.self, to: UnsafeRawPointer.self)
let name: [UInt8] = [120] // Swift mangling for the first generic parameter.
name.withUnsafeBufferPointer { buffer in
    let expected = original(buffer.baseAddress!, buffer.count, descriptor, arguments)
    let actual = candidate(buffer.baseAddress!, buffer.count, descriptor, arguments)
    precondition(expected == intMetadata && actual == expected)
}
print("PASS: contextual generic parameter resolves to Int")
