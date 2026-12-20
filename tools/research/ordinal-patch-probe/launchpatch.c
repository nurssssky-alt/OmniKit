// launcher: spawn a target suspended, apply several in-memory patches named by
// environment variables, then resume.
//
// Env:
//   OMNIKIT_PATHPAIRS="old=>new;old2=>new2"
//   OMNIKIT_ORDINALPATCHES="symbol=ord;symbol2=ord2"
//   (other NAME=VALUE entries become the child's environment)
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

static kern_return_t task_read(task_t t, uint64_t a, void *b, vm_size_t n) {
    vm_size_t got = 0;
    kern_return_t kr = vm_read_overwrite(t, (vm_address_t)a, n, (vm_address_t)b, &got);
    return (kr == KERN_SUCCESS && got == n) ? KERN_SUCCESS : KERN_FAILURE;
}
static kern_return_t task_write(task_t t, uint64_t a, const void *b, vm_size_t n) {
    return vm_write(t, (vm_address_t)a, (vm_offset_t)b, (mach_msg_type_number_t)n);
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

static int patch_path(task_t task, uint64_t base, const char *old_name, const char *new_path) {
    struct mach_header_64 header;
    if (task_read(task, base, &header, sizeof(header)) != KERN_SUCCESS) return -1;
    uint64_t commands = base + sizeof(header);
    for (uint32_t i = 0; i < header.ncmds; i++) {
        struct load_command command;
        if (task_read(task, commands, &command, sizeof(command)) != KERN_SUCCESS) return -1;
        if (command.cmd == LC_LOAD_DYLIB || command.cmd == LC_LOAD_WEAK_DYLIB ||
            command.cmd == LC_REEXPORT_DYLIB || command.cmd == (LC_LOAD_DYLIB | LC_REQ_DYLD) ||
            command.cmd == (LC_LOAD_WEAK_DYLIB | LC_REQ_DYLD)) {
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
                        fprintf(stderr, "launchpatch: path too long (%zu > %zu)\n",
                                strlen(new_path) + 1, capacity);
                        return -1;
                    }
                    uint64_t page = name_addr & ~(uint64_t)0x3fff;
                    kern_return_t kr = vm_protect(task, (vm_address_t)page, 0x4000, FALSE,
                                                  VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY);
                    if (kr != KERN_SUCCESS) return -1;
                    char buffer[512];
                    memset(buffer, 0, sizeof(buffer));
                    memcpy(buffer, new_path, strlen(new_path));
                    if (task_write(task, name_addr, buffer, capacity) != KERN_SUCCESS) return -1;
                    printf("launchpatch: path %s -> %s\n", name, new_path);
                    return 0;
                }
            }
        }
        commands += command.cmdsize;
    }
    fprintf(stderr, "launchpatch: dependency %s not found\n", old_name);
    return -1;
}

static int patch_ordinal(task_t task, uint64_t base, const char *symbol, unsigned long new_ordinal) {
    struct mach_header_64 header;
    if (task_read(task, base, &header, sizeof(header)) != KERN_SUCCESS) return (fprintf(stderr, "ordinal fail line %d\n", __LINE__), -1);
    uint64_t commands = base + sizeof(header);
    uint64_t fixups_addr = 0;
    for (uint32_t i = 0; i < header.ncmds; i++) {
        struct load_command command;
        if (task_read(task, commands, &command, sizeof(command)) != KERN_SUCCESS) return (fprintf(stderr, "ordinal fail line %d\n", __LINE__), -1);
        if (command.cmd == LC_DYLD_CHAINED_FIXUPS) {
            struct linkedit_data_command fixups;
            if (task_read(task, commands, &fixups, sizeof(fixups)) != KERN_SUCCESS) return (fprintf(stderr, "ordinal fail line %d\n", __LINE__), -1);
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
            break;
        }
        commands += command.cmdsize;
    }
    if (!fixups_addr) return (fprintf(stderr, "ordinal fail line %d\n", __LINE__), -1);
    struct { uint32_t version, starts, imports, symbols, count, ifmt, sfmt; } fx;
    if (task_read(task, fixups_addr, &fx, sizeof(fx)) != KERN_SUCCESS) return (fprintf(stderr, "ordinal fail line %d\n", __LINE__), -1);
    if (fx.version != 0 || fx.ifmt != 1 || fx.sfmt != 0) return (fprintf(stderr, "ordinal fail line %d\n", __LINE__), -1);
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
        if (strcmp(cand, symbol) != 0 && strcmp(name, symbol) != 0 &&
            strcmp(name + (name[0] == '_' ? 1 : 0), symbol + (symbol[0] == '_' ? 1 : 0)) != 0)
            continue;
        uint32_t patched = (entry & ~0xffu) | (uint32_t)new_ordinal;
        uint64_t page = entry_addr & ~(uint64_t)0x3fff;
        kern_return_t kr = vm_protect(task, (vm_address_t)page, 0x4000, FALSE,
                                      VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY);
        if (kr != KERN_SUCCESS) return (fprintf(stderr, "ordinal fail line %d\n", __LINE__), -1);
        if (task_write(task, entry_addr, &patched, 4) != KERN_SUCCESS) return (fprintf(stderr, "ordinal fail line %d\n", __LINE__), -1);
        printf("launchpatch: ordinal %s %u -> %lu\n", name, entry & 0xff, new_ordinal);
        return 0;
    }
    fprintf(stderr, "launchpatch: ordinal symbol %s not found\n", symbol);
    return (fprintf(stderr, "ordinal fail line %d\n", __LINE__), -1);
}

int main(int argc, char **argv) {
    if (argc < 2) {
        fprintf(stderr, "usage: launchpatch <path> [NAME=VALUE ...]\n");
        return 2;
    }
    const char *path = argv[1];
    char **child_env = calloc((size_t)(argc + 1), sizeof(char *));
    size_t env_count = 0;
    for (int i = 2; i < argc; i++) child_env[env_count++] = argv[i];
    child_env[env_count] = NULL;

    int pipefd[2];
    if (pipe(pipefd) != 0) { perror("pipe"); return 2; }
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
    if (result != 0) { fprintf(stderr, "launchpatch: posix_spawn: %s\n", strerror(result)); return 2; }
    printf("launchpatch: pid %d suspended\n", pid);
    task_t task = MACH_PORT_NULL;
    kern_return_t kr = task_for_pid(mach_task_self(), pid, &task);
    for (int attempt = 0; attempt < 100 && kr != KERN_SUCCESS; attempt++) {
        usleep(20000);
        kr = task_for_pid(mach_task_self(), pid, &task);
    }
    if (kr != KERN_SUCCESS) { fprintf(stderr, "launchpatch: task_for_pid %d\n", kr); kill(pid, SIGKILL); return 1; }
    uint64_t base = find_executable_base(task);
    int ok = base != 0;
    if (!ok) fprintf(stderr, "launchpatch: no Mach-O header\n");
    const char *pairs = getenv("OMNIKIT_PATHPAIRS");
    if (ok && pairs) {
        /* A carrier per framework grows past 2 KB; stack buffers that are
           too small truncate a path mid-name (silently, so the wrong carrier
           is loaded). Use a heap copy. */
        char *copy = strdup(pairs);
        if (!copy) { ok = 0; }
        if (ok) {
            char *save = NULL;
            for (char *item = strtok_r(copy, ";", &save); item; item = strtok_r(NULL, ";", &save)) {
                char *arrow = strstr(item, "=>");
                if (!arrow) { ok = 0; break; }
                *arrow = '\0';
                if (patch_path(task, base, item, arrow + 2) != 0) { ok = 0; break; }
            }
        }
        free(copy);
    }
    const char *ords = getenv("OMNIKIT_ORDINALPATCHES");
    if (ok && ords) {
        char *copy = strdup(ords);
        if (!copy) { ok = 0; }
        if (ok) {
            char *save = NULL;
            for (char *item = strtok_r(copy, ";", &save); item; item = strtok_r(NULL, ";", &save)) {
                char *eq = strchr(item, '=');
                if (!eq) { ok = 0; break; }
                *eq = '\0';
                unsigned long ord = strtoul(eq + 1, NULL, 0);
                if (patch_ordinal(task, base, item, ord) != 0) { ok = 0; break; }
            }
        }
        free(copy);
    }
    const char *codep = getenv("OMNIKIT_CODEPATCHES");
    if (ok && codep) {
        char *copy = strdup(codep);
        if (!copy) { ok = 0; }
        if (ok) {
            char *save = NULL;
            for (char *item = strtok_r(copy, ";", &save); item; item = strtok_r(NULL, ";", &save)) {
                char *eq = strchr(item, '=');
                if (!eq) { ok = 0; break; }
                *eq = '\0';
                uint64_t addr = strtoull(item, NULL, 0);
                unsigned char bytes[64];
                size_t n = 0;
                const char *hex = eq + 1;
                while (hex[0] && hex[1] && n < sizeof(bytes)) {
                    char pair[3] = { hex[0], hex[1], 0 };
                    bytes[n++] = (unsigned char)strtoul(pair, NULL, 16);
                    hex += 2;
                }
                if (!n) { ok = 0; break; }
                uint64_t page = addr & ~(uint64_t)0x3fff;
                size_t span = ((addr + n - page) + 0x3fff) & ~(size_t)0x3fff;
                kern_return_t kr2 = vm_protect(task, (vm_address_t)page, (vm_size_t)span, FALSE,
                                               VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY);
                if (kr2 != KERN_SUCCESS) {
                    fprintf(stderr, "launchpatch: codepatch vm_protect %d at %llx\n",
                            kr2, (unsigned long long)page);
                    ok = 0; break;
                }
                kr2 = task_write(task, addr, bytes, (vm_size_t)n);
                if (kr2 != KERN_SUCCESS) {
                    fprintf(stderr, "launchpatch: codepatch write %d\n", kr2);
                    ok = 0; break;
                }
                printf("launchpatch: codepatch %llu bytes at 0x%llx\n",
                       (unsigned long)n, (unsigned long long)addr);
            }
        }
        free(copy);
    }
    const char *basep = getenv("OMNIKIT_BASEPATCHES");
    if (ok && basep) {
        char *copy = strdup(basep);
        if (copy) {
            char *save = NULL;
            for (char *item = strtok_r(copy, ";", &save); item; item = strtok_r(NULL, ";", &save)) {
                char *eq = strchr(item, '=');
                if (!eq) { ok = 0; break; }
                *eq = '\0';
                uint64_t off = strtoull(item, NULL, 0);
                uint64_t addr = base + off;
                unsigned char bytes[64];
                size_t n = 0;
                const char *hex = eq + 1;
                while (hex[0] && hex[1] && n < sizeof(bytes)) {
                    char pair[3] = { hex[0], hex[1], 0 };
                    bytes[n++] = (unsigned char)strtoul(pair, NULL, 16);
                    hex += 2;
                }
                if (!n) { ok = 0; break; }
                uint64_t page = addr & ~(uint64_t)0x3fff;
                size_t span = ((addr + n - page) + 0x3fff) & ~(size_t)0x3fff;
                kern_return_t kr2 = vm_protect(task, (vm_address_t)page, (vm_size_t)span, FALSE,
                                               VM_PROT_READ | VM_PROT_WRITE);
                if (kr2 != KERN_SUCCESS) {
                    fprintf(stderr, "launchpatch: basepatch vm_protect %d at 0x%llx\n", kr2,
                            (unsigned long long)page);
                    ok = 0; break;
                }
                kr2 = task_write(task, addr, bytes, (vm_size_t)n);
                if (kr2 != KERN_SUCCESS) { fprintf(stderr, "launchpatch: basepatch write %d\n", kr2); ok = 0; break; }
                printf("launchpatch: basepatch %zu bytes at base+0x%llx\n", n, (unsigned long long)off);
            }
            free(copy);
        }
    }
    if (!ok) { kill(pid, SIGKILL); close(pipefd[0]); return 1; }
    kr = task_resume(task);
    printf("launchpatch: task_resume %d\n", kr);
    close(pipefd[1]);
    int status = 0;
    waitpid(pid, &status, 0);
    if (WIFEXITED(status)) printf("launchpatch: exited %d\n", WEXITSTATUS(status));
    else if (WIFSIGNALED(status)) printf("launchpatch: signal %d\n", WTERMSIG(status));
    char buf[4096];
    ssize_t n;
    while ((n = read(pipefd[0], buf, sizeof(buf))) > 0) fwrite(buf, 1, (size_t)n, stdout);
    close(pipefd[0]);
    return 0;
}
