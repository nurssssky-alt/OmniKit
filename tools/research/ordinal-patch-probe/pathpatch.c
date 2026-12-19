// root helper: spawn a target suspended, rewrite the path of one LC_LOAD_DYLIB
// (matched by its current install name) to a new path that must fit inside
// the original load command, then resume.
//
// Usage: pathpatch <path> <old-dylib-name> <new-dylib-path> [NAME=VALUE ...]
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

static kern_return_t task_read(task_t task, uint64_t address, void *buffer, vm_size_t size) {
    vm_size_t got = 0;
    kern_return_t kr = vm_read_overwrite(task, (vm_address_t)address, size,
                                         (vm_address_t)buffer, &got);
    return (kr == KERN_SUCCESS && got == size) ? KERN_SUCCESS : KERN_FAILURE;
}

static kern_return_t task_write(task_t task, uint64_t address, const void *buffer, vm_size_t size) {
    return vm_write(task, (vm_address_t)address, (vm_offset_t)buffer,
                    (mach_msg_type_number_t)size);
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

static int patch_path(task_t task, uint64_t base, const char *old_name,
                      const char *new_path, int *out_ordinal) {
    struct mach_header_64 header;
    if (task_read(task, base, &header, sizeof(header)) != KERN_SUCCESS) {
        fprintf(stderr, "pathpatch: cannot read target header\n");
        return -1;
    }
    uint64_t commands = base + sizeof(header);
    int dep_ordinal = 0;
    for (uint32_t i = 0; i < header.ncmds; i++) {
        struct load_command command;
        if (task_read(task, commands, &command, sizeof(command)) != KERN_SUCCESS) {
            fprintf(stderr, "pathpatch: truncated load commands\n");
            return -1;
        }
        if (command.cmd == LC_LOAD_DYLIB || command.cmd == LC_LOAD_WEAK_DYLIB ||
            command.cmd == LC_REEXPORT_DYLIB || command.cmd == (LC_LOAD_DYLIB | LC_REQ_DYLD) ||
            command.cmd == (LC_LOAD_WEAK_DYLIB | LC_REQ_DYLD)) {
            dep_ordinal++;
            struct dylib_command dylib;
            if (task_read(task, commands, &dylib, sizeof(dylib)) == KERN_SUCCESS) {
                uint64_t name_addr = commands + dylib.dylib.name.offset;
                char name[512];
                size_t len = 0;
                while (len + 1 < sizeof(name)) {
                    char c = 0;
                    if (task_read(task, name_addr + len, &c, 1) != KERN_SUCCESS) break;
                    name[len++] = c;
                    if (c == '\0') break;
                }
                name[sizeof(name) - 1] = '\0';
                if (strcmp(name, old_name) == 0) {
                    size_t capacity = command.cmdsize - 24;
                    if (strlen(new_path) + 1 > capacity) {
                        fprintf(stderr, "pathpatch: new path too long: %zu > %zu\n",
                                strlen(new_path) + 1, capacity);
                        return -1;
                    }
                    uint64_t page = name_addr & ~(uint64_t)0x3fff;
                    kern_return_t kr = vm_protect(task, (vm_address_t)page, 0x4000, FALSE,
                                                  VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY);
                    if (kr != KERN_SUCCESS) {
                        fprintf(stderr, "pathpatch: vm_protect failed: %d\n", kr);
                        return -1;
                    }
                    char buffer[512];
                    memset(buffer, 0, sizeof(buffer));
                    memcpy(buffer, new_path, strlen(new_path));
                    kr = task_write(task, name_addr, buffer, capacity);
                    if (kr != KERN_SUCCESS) {
                        fprintf(stderr, "pathpatch: vm_write failed: %d\n", kr);
                        return -1;
                    }
                    *out_ordinal = dep_ordinal;
                    printf("pathpatch: LC_LOAD_DYLIB ordinal %d rewritten\n", dep_ordinal);
                    printf("pathpatch:   old %s\npathpatch:   new %s\n", name, new_path);
                    return 0;
                }
            }
        }
        commands += command.cmdsize;
    }
    fprintf(stderr, "pathpatch: dependency %s not found\n", old_name);
    return -1;
}

static int patch_ordinal(task_t task, uint64_t base, const char *symbol,
                         unsigned long new_ordinal) {
    struct mach_header_64 header;
    if (task_read(task, base, &header, sizeof(header)) != KERN_SUCCESS) return -1;
    uint64_t commands = base + sizeof(header);
    uint64_t fixups_addr = 0;
    for (uint32_t i = 0; i < header.ncmds; i++) {
        struct load_command command;
        if (task_read(task, commands, &command, sizeof(command)) != KERN_SUCCESS) return -1;
        if (command.cmd == LC_DYLD_CHAINED_FIXUPS) {
            struct linkedit_data_command fixups;
            if (task_read(task, commands, &fixups, sizeof(fixups)) != KERN_SUCCESS) return -1;
            uint64_t seg_fileoff = 0;
            // translate file offset using segment commands (same as spawnpatch)
            uint64_t c2 = base + sizeof(header);
            for (uint32_t k = 0; k < header.ncmds; k++) {
                struct load_command cm;
                if (task_read(task, c2, &cm, sizeof(cm)) != KERN_SUCCESS) break;
                if (cm.cmd == LC_SEGMENT_64) {
                    struct segment_command_64 sg;
                    if (task_read(task, c2, &sg, sizeof(sg)) == KERN_SUCCESS &&
                        fixups.dataoff >= sg.fileoff &&
                        (uint64_t)fixups.dataoff < sg.fileoff + sg.filesize) {
                        uint64_t slide = base - 0x100000000ULL;
                        fixups_addr = slide + sg.vmaddr + (fixups.dataoff - sg.fileoff);
                        break;
                    }
                }
                c2 += cm.cmdsize;
            }
            (void)seg_fileoff;
            break;
        }
        commands += command.cmdsize;
    }
    if (!fixups_addr) return -1;
    struct { uint32_t version, starts, imports, symbols, count, ifmt, sfmt; } fx;
    if (task_read(task, fixups_addr, &fx, sizeof(fx)) != KERN_SUCCESS) return -1;
    if (fx.version != 0 || fx.ifmt != 1 || fx.sfmt != 0) return -1;
    for (uint32_t i = 0; i < fx.count; i++) {
        uint64_t entry_addr = fixups_addr + fx.imports + i * 4;
        uint32_t entry = 0;
        if (task_read(task, entry_addr, &entry, 4) != KERN_SUCCESS) break;
        uint64_t name_addr = fixups_addr + fx.symbols + (entry >> 9);
        char name[256];
        size_t len = 0;
        while (len + 1 < sizeof(name)) {
            char c = 0;
            if (task_read(task, name_addr + len, &c, 1) != KERN_SUCCESS) break;
            name[len++] = c;
            if (c == '\0') break;
        }
        name[sizeof(name) - 1] = '\0';
        const char *cand = name[0] == '_' ? name + 1 : name;
        if (strcmp(cand, symbol) != 0 && strcmp(name, symbol) != 0) continue;
        uint32_t patched = (entry & ~0xffu) | (uint32_t)new_ordinal;
        uint64_t page = entry_addr & ~(uint64_t)0x3fff;
        kern_return_t kr = vm_protect(task, (vm_address_t)page, 0x4000, FALSE,
                                      VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY);
        if (kr != KERN_SUCCESS) return -1;
        if (task_write(task, entry_addr, &patched, 4) != KERN_SUCCESS) return -1;
        printf("pathpatch: ordinal patch %s %u -> %u\n", name, entry & 0xff, new_ordinal);
        return 0;
    }
    fprintf(stderr, "pathpatch: ordinal symbol %s not found\n", symbol);
    return -1;
}

static char pending_symbol_copy[256];
static const char *pending_symbol = NULL;
static unsigned long pending_ordinal = 0;

int main(int argc, char **argv) {
    if (argc < 4) {
        fprintf(stderr, "usage: pathpatch <path> <old-dylib-name> <new-path> [SYMBOL=ORDINAL] [NAME=VALUE ...]\n");
        return 2;
    }
    const char *path = argv[1];
    const char *old_name = argv[2];
    const char *new_path = argv[3];

    char **child_env = calloc((size_t)(argc + 1), sizeof(char *));
    if (!child_env) return 2;
    size_t env_count = 0;
    for (int i = 4; i < argc; i++) {
        if (strchr(argv[i], '=') && strncmp(argv[i], "_", 1) == 0) {
            // SYMBOL=ORDINAL form
            const char *eq = strchr(argv[i], '=');
            static char sym[256];
            size_t n = (size_t)(eq - argv[i]);
            if (n >= sizeof(sym)) n = sizeof(sym) - 1;
            memcpy(sym, argv[i], n);
            sym[n] = '\0';
            pending_symbol = sym;
            pending_ordinal = strtoul(eq + 1, NULL, 0);
            continue;
        }
        child_env[env_count++] = argv[i];
    }
    child_env[env_count] = NULL;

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
    posix_spawnattr_setflags(&attributes, POSIX_SPAWN_START_SUSPENDED);

    char *child_argv[] = { (char *)path, NULL };
    pid_t pid = 0;
    int result = posix_spawn(&pid, path, &actions, &attributes, child_argv, child_env);
    if (result != 0) {
        fprintf(stderr, "pathpatch: posix_spawn failed: %s\n", strerror(result));
        return 2;
    }
    printf("pathpatch: spawned pid %d suspended\n", pid);

    task_t task = MACH_PORT_NULL;
    kern_return_t kr = task_for_pid(mach_task_self(), pid, &task);
    for (int attempt = 0; attempt < 100 && kr != KERN_SUCCESS; attempt++) {
        usleep(20000);
        kr = task_for_pid(mach_task_self(), pid, &task);
    }
    if (kr != KERN_SUCCESS) {
        fprintf(stderr, "pathpatch: task_for_pid failed: %d\n", kr);
        kill(pid, SIGKILL);
        return 1;
    }

    int ok = 1;
    uint64_t base = find_executable_base(task);
    if (!base) {
        fprintf(stderr, "pathpatch: could not locate Mach-O header\n");
        ok = 0;
    } else {
        int ordinal = 0;
        if (patch_path(task, base, old_name, new_path, &ordinal) != 0 || !ordinal) ok = 0;
        if (ok && pending_symbol && patch_ordinal(task, base, pending_symbol, pending_ordinal) != 0) ok = 0;
    }
    if (!ok) {
        kill(pid, SIGKILL);
        close(pipefd[0]);
        return 1;
    }

    kr = task_resume(task);
    printf("pathpatch: task_resume %d\n", kr);
    close(pipefd[1]);

    int status = 0;
    waitpid(pid, &status, 0);
    if (WIFEXITED(status)) {
        printf("pathpatch: child exited with status %d\n", WEXITSTATUS(status));
    } else if (WIFSIGNALED(status)) {
        printf("pathpatch: child killed by signal %d\n", WTERMSIG(status));
    } else {
        printf("pathpatch: child status 0x%x\n", status);
    }
    char buf[4096];
    ssize_t n;
    while ((n = read(pipefd[0], buf, sizeof(buf))) > 0) {
        fwrite(buf, 1, (size_t)n, stdout);
    }
    close(pipefd[0]);
    return 0;
}
