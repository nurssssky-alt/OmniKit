// root helper for the ordinal-patch probe.
//
// Starts a target suspended (POSIX_SPAWN_START_SUSPENDED), reads its
// LC_DYLD_CHAINED_FIXUPS import table through task_for_pid, rewrites the
// library ordinal of one named import in the mapped __LINKEDIT page, and
// resumes it. An ordinal of 0 leaves the target untouched as a baseline.
//
// Usage: spawnpatch <path> <symbol> <new-ordinal> [NAME=VALUE ...]
// Environment assignments are passed to the child. The child's stdout and
// stderr are relayed, and the exit status or terminating signal is printed.
#include <mach/mach.h>
#include <mach/vm_map.h>
#include <mach/vm_region.h>
#include <mach-o/loader.h>
#include <signal.h>
#include <spawn.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

struct chained_fixups_header {
    uint32_t fixups_version;
    uint32_t starts_offset;
    uint32_t imports_offset;
    uint32_t symbols_offset;
    uint32_t imports_count;
    uint32_t imports_format;
    uint32_t symbols_format;
};

static kern_return_t task_read(task_t task, uint64_t address, void *buffer,
                               vm_size_t size) {
    vm_size_t got = 0;
    kern_return_t kr = vm_read_overwrite(task, (vm_address_t)address, size,
                                         (vm_address_t)buffer, &got);
    return (kr == KERN_SUCCESS && got == size) ? KERN_SUCCESS : KERN_FAILURE;
}

static kern_return_t task_write(task_t task, uint64_t address,
                                const void *buffer, vm_size_t size) {
    return vm_write(task, (vm_address_t)address, (vm_offset_t)buffer,
                    (mach_msg_type_number_t)size);
}

// Reads a NUL-terminated string out of the task, bounded by `limit` bytes.
static int task_read_string(task_t task, uint64_t address, char *out,
                            size_t limit) {
    for (size_t i = 0; i < limit; i++) {
        char c = 0;
        if (task_read(task, address + i, &c, 1) != KERN_SUCCESS) return -1;
        out[i] = c;
        if (c == '\0') return 0;
    }
    out[limit - 1] = '\0';
    return -1;
}

static uint64_t find_executable_base(task_t task) {
    vm_address_t cursor = 0;
    while (1) {
        vm_size_t size = 0;
        vm_region_basic_info_data_64_t info;
        mach_msg_type_number_t count = VM_REGION_BASIC_INFO_COUNT_64;
        mach_port_t object = MACH_PORT_NULL;
        kern_return_t kr = vm_region_64(task, &cursor, &size, VM_REGION_BASIC_INFO_64,
                                        (vm_region_info_t)&info, &count, &object);
        if (kr != KERN_SUCCESS) break;
        if (info.protection & VM_PROT_READ) {
            struct mach_header_64 header;
            if (task_read(task, cursor, &header, sizeof(header)) == KERN_SUCCESS &&
                header.magic == MH_MAGIC_64 && header.filetype == MH_EXECUTE) {
                return cursor;
            }
        }
        cursor += size;
    }
    return 0;
}

// Walks the segment commands and translates a file offset into the address
// inside the task. Executables keep __TEXT at vmaddr 0x100000000, so the
// runtime slide is text_base - 0x100000000; a segment whose file range holds
// the offset maps at slide + vmaddr + (fileoff - segment_fileoff).
static uint64_t file_offset_to_address(task_t task, uint64_t base,
                                       uint32_t fileoff, uint64_t *out_fileoff) {
    struct mach_header_64 header;
    if (task_read(task, base, &header, sizeof(header)) != KERN_SUCCESS) return 0;
    uint64_t commands = base + sizeof(header);
    for (uint32_t i = 0; i < header.ncmds; i++) {
        struct load_command command;
        if (task_read(task, commands, &command, sizeof(command)) != KERN_SUCCESS) break;
        if (command.cmd == LC_SEGMENT_64) {
            struct segment_command_64 segment;
            if (task_read(task, commands, &segment, sizeof(segment)) == KERN_SUCCESS &&
                fileoff >= segment.fileoff &&
                (uint64_t)fileoff < segment.fileoff + segment.filesize) {
                uint64_t slide = base - 0x100000000ULL;
                *out_fileoff = segment.fileoff;
                return slide + segment.vmaddr + (fileoff - segment.fileoff);
            }
        }
        commands += command.cmdsize;
    }
    return 0;
}

static int patch_import(task_t task, uint64_t base, const char *symbol,
                        unsigned long new_ordinal, int *out_found) {
    struct mach_header_64 header;
    if (task_read(task, base, &header, sizeof(header)) != KERN_SUCCESS) {
        fprintf(stderr, "spawnpatch: cannot read target header\n");
        return -1;
    }
    printf("spawnpatch: target __TEXT 0x%llx magic 0x%x ncmds %u\n",
           (unsigned long long)base, header.magic, header.ncmds);

    uint64_t commands = base + sizeof(header);
    uint64_t fixups_addr = 0;
    for (uint32_t i = 0; i < header.ncmds; i++) {
        struct load_command command;
        if (task_read(task, commands, &command, sizeof(command)) != KERN_SUCCESS) {
            fprintf(stderr, "spawnpatch: truncated load commands\n");
            return -1;
        }
        if (command.cmd == LC_DYLD_CHAINED_FIXUPS) {
            struct linkedit_data_command fixups;
            if (task_read(task, commands, &fixups, sizeof(fixups)) != KERN_SUCCESS) {
                return -1;
            }
            uint64_t segment_fileoff = 0;
            fixups_addr = file_offset_to_address(task, base, fixups.dataoff, &segment_fileoff);
            printf("spawnpatch: LC_DYLD_CHAINED_FIXUPS dataoff %u datasize %u addr 0x%llx (segment fileoff %llu)\n",
                   fixups.dataoff, fixups.datasize, (unsigned long long)fixups_addr,
                   (unsigned long long)segment_fileoff);
            break;
        }
        commands += command.cmdsize;
    }
    if (!fixups_addr) {
        fprintf(stderr, "spawnpatch: no LC_DYLD_CHAINED_FIXUPS\n");
        return -1;
    }

    struct chained_fixups_header fixups;
    if (task_read(task, fixups_addr, &fixups, sizeof(fixups)) != KERN_SUCCESS) {
        fprintf(stderr, "spawnpatch: cannot read fixups header\n");
        return -1;
    }
    printf("spawnpatch: fixups version %u imports_offset %u symbols_offset %u count %u format %u/%u\n",
           fixups.fixups_version, fixups.imports_offset, fixups.symbols_offset,
           fixups.imports_count, fixups.imports_format, fixups.symbols_format);
    if (fixups.fixups_version != 0 || fixups.imports_format != 1 ||
        fixups.symbols_format != 0) {
        fprintf(stderr, "spawnpatch: unsupported fixups format\n");
        return -1;
    }

    for (uint32_t i = 0; i < fixups.imports_count; i++) {
        uint64_t entry_addr = fixups_addr + fixups.imports_offset + i * 4;
        uint32_t entry = 0;
        if (task_read(task, entry_addr, &entry, 4) != KERN_SUCCESS) break;
        char name[256];
        if (task_read_string(task, fixups_addr + fixups.symbols_offset + (entry >> 9), name,
                             sizeof(name)) != 0) {
            continue;
        }
        // The imports table carries the C symbol spelling, which starts with
        // the Mach-O underscore for the Swift name.
        const char *candidate = name;
        if (candidate[0] == '_') candidate++;
        if (strcmp(candidate, symbol) != 0 && strcmp(name, symbol) != 0) continue;

        uint32_t ordinal = entry & 0xff;
        printf("spawnpatch: import #%u at 0x%llx entry 0x%08x ordinal %u weak %u name %s\n",
               i, (unsigned long long)entry_addr, entry, ordinal, (entry >> 8) & 1, name);
        *out_found = 1;
        if (new_ordinal == 0) {
            printf("spawnpatch: ordinal 0, leaving the entry unchanged\n");
            return 0;
        }
        if (new_ordinal > 0xff) {
            fprintf(stderr, "spawnpatch: ordinal must fit in one byte\n");
            return -1;
        }
        uint32_t patched = (entry & ~0xffu) | (uint32_t)new_ordinal;
        uint64_t page = entry_addr & ~(uint64_t)0x3fff;
        kern_return_t kr = vm_protect(task, (vm_address_t)page, 0x4000, FALSE,
                                      VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY);
        if (kr != KERN_SUCCESS) {
            fprintf(stderr, "spawnpatch: vm_protect(COPY) failed: %d\n", kr);
            return -1;
        }
        kr = task_write(task, entry_addr, &patched, 4);
        if (kr != KERN_SUCCESS) {
            fprintf(stderr, "spawnpatch: vm_write failed: %d\n", kr);
            return -1;
        }
        uint32_t check = 0;
        if (task_read(task, entry_addr, &check, 4) != KERN_SUCCESS || check != patched) {
            fprintf(stderr, "spawnpatch: write readback mismatch: 0x%08x\n", check);
            return -1;
        }
        printf("spawnpatch: patched import #%u to ordinal %u (entry 0x%08x)\n",
               i, (unsigned)new_ordinal, patched);
        return 0;
    }
    fprintf(stderr, "spawnpatch: symbol %s not found in imports\n", symbol);
    return -1;
}

int main(int argc, char **argv) {
    if (argc < 4) {
        fprintf(stderr, "usage: spawnpatch <path> <symbol> <ordinal> [NAME=VALUE ...]\n");
        return 2;
    }
    const char *path = argv[1];
    const char *symbol = argv[2];
    unsigned long new_ordinal = strtoul(argv[3], NULL, 0);

    // Only the assignments named on the command line are passed; the helper
    // does not forward its own environment.
    char **child_env = calloc((size_t)(argc + 1), sizeof(char *));
    if (!child_env) return 2;
    size_t env_count = 0;
    for (int i = 4; i < argc; i++) child_env[env_count++] = argv[i];

    int pipefd[2];
    if (pipe(pipefd) != 0) {
        perror("pipe");
        return 2;
    }

    posix_spawn_file_actions_t actions;
    posix_spawn_file_actions_init(&actions);
    posix_spawn_file_actions_adddup2(&actions, pipefd[1], STDOUT_FILENO);
    posix_spawn_file_actions_adddup2(&actions, pipefd[1], STDERR_FILENO);
    posix_spawn_file_actions_addclose(&actions, pipefd[0]);

    posix_spawnattr_t attributes;
    posix_spawnattr_init(&attributes);
    short flags = POSIX_SPAWN_START_SUSPENDED;
    posix_spawnattr_setflags(&attributes, flags);

    char *child_argv[] = { (char *)path, NULL };
    pid_t pid = 0;
    int result = posix_spawn(&pid, path, &actions, &attributes, child_argv, child_env);
    if (result != 0) {
        fprintf(stderr, "spawnpatch: posix_spawn failed: %s\n", strerror(result));
        return 2;
    }
    printf("spawnpatch: spawned pid %d suspended\n", pid);

    task_t task = MACH_PORT_NULL;
    kern_return_t kr = task_for_pid(mach_task_self(), pid, &task);
    for (int attempt = 0; attempt < 100 && kr != KERN_SUCCESS; attempt++) {
        usleep(20000);
        kr = task_for_pid(mach_task_self(), pid, &task);
    }
    if (kr != KERN_SUCCESS) {
        fprintf(stderr, "spawnpatch: task_for_pid failed: %d\n", kr);
        kill(pid, SIGKILL);
        return 1;
    }

    int status_ok = 1;
    uint64_t base = find_executable_base(task);
    if (!base) {
        fprintf(stderr, "spawnpatch: could not locate executable Mach-O header\n");
        status_ok = 0;
    } else {
        int found = 0;
        if (patch_import(task, base, symbol, new_ordinal, &found) != 0) {
            status_ok = 0;
        } else if (!found) {
            status_ok = 0;
        }
    }

    if (!status_ok) {
        kill(pid, SIGKILL);
        close(pipefd[0]);
        close(pipefd[1]);
        return 1;
    }

    kr = task_resume(task);
    printf("spawnpatch: task_resume %d\n", kr);
    close(pipefd[1]);

    char buffer[4096];
    ssize_t got;
    fflush(stdout);
    while ((got = read(pipefd[0], buffer, sizeof(buffer))) > 0) {
        fwrite(buffer, 1, (size_t)got, stdout);
    }
    fflush(stdout);
    close(pipefd[0]);

    int status = 0;
    waitpid(pid, &status, 0);
    if (WIFEXITED(status)) {
        printf("spawnpatch: child exited %d\n", WEXITSTATUS(status));
        return 0;
    }
    if (WIFSIGNALED(status)) {
        printf("spawnpatch: child signal %d\n", WTERMSIG(status));
        return 0;
    }
    printf("spawnpatch: child status 0x%x\n", status);
    return 0;
}
