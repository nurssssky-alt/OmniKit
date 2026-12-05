#include <fcntl.h>
#include <unistd.h>

__attribute__((constructor)) static void mark_constructor(void) {
    int fd = open("/var/jb/tmp/omnikit-symbol-probe/constructor-ran", O_WRONLY | O_CREAT | O_TRUNC, 0600);
    if (fd >= 0) { (void)write(fd, "ran", 3); close(fd); }
}
