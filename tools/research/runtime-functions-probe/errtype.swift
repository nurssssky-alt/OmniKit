// A concrete `Error`-conforming enum for the device verifier.
//
// `swift_willThrowTypedImpl` needs a Swift error value's type metadata and its
// `Error` conformance witness table. Compiling this file as module `RfErr`
// emits both under the names `test-client.c` references:
//
//   _$s5RfErr1EON                (type metadata)
//   _$s5RfErr1EOs5ErrorAAMc      (Swift.Error conformance witness table)
public enum E: Error { case x }
