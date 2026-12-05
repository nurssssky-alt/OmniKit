import Darwin
import Foundation
errno = EINVAL
let value = errno
let code = POSIXErrorCode(rawValue: value)
let ignored = SIG_IGN
let previous = signal(SIGUSR1, ignored)
_ = signal(SIGUSR1, previous)
let stream = stderr
let url = URLComponents(string: "https://example.com/a?b=c")
if value != EINVAL || code != .EINVAL || code?.rawValue != EINVAL || fileno(stream) != STDERR_FILENO || url?.host != "example.com" { fatalError("unexpected result") }
withExtendedLifetime((ignored, stream)) {}
print("PASS: Darwin errno, POSIXErrorCode, SIG_IGN and stderr; Foundation URLComponents")
