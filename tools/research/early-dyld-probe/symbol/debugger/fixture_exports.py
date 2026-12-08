"""Conservative symbol lookup for the debugger's own test dylibs only."""
from pathlib import Path
import subprocess


def availability(provider, symbol, root):
    """Return True, False, or None when this fixture lookup is uncertain."""
    root = Path(root).resolve()
    visiting = set()
    memo = {}

    def inspect(path):
        path = path.resolve()
        if not path.is_relative_to(root) or not path.is_file() or path in visiting:
            return None
        if path in memo:
            return memo[path]
        visiting.add(path)
        try:
            exports = subprocess.check_output(['/usr/bin/nm', '-gU', str(path)], text=True, stderr=subprocess.PIPE)
            if any(line.split()[-1:] == [symbol] for line in exports.splitlines()):
                result = True
            else:
                # Symbol-level reexport aliases require export-trie interpretation.
                details = subprocess.check_output(['xcrun', 'dyld_info', '-exports', str(path)], text=True, stderr=subprocess.PIPE)
                if 're-export' in details.lower() or 'reexport' in details.lower():
                    return None
                commands = subprocess.check_output(['/usr/bin/otool', '-l', str(path)], text=True, stderr=subprocess.PIPE)
                lines = commands.splitlines()
                dependencies = []
                for index, line in enumerate(lines):
                    if line.strip() != 'cmd LC_REEXPORT_DYLIB':
                        continue
                    following = lines[index + 1:index + 5]
                    name_lines = [item.strip() for item in following if item.strip().startswith('name ')]
                    if len(name_lines) != 1 or ' (offset ' not in name_lines[0]:
                        return None
                    dependencies.append(name_lines[0][5:].rsplit(' (offset ', 1)[0])
                results = []
                for name in dependencies:
                    if name.startswith('@rpath/'):
                        child = root / name[len('@rpath/'):]
                    elif name.startswith('@loader_path/'):
                        child = path.parent / name[len('@loader_path/'):]
                    else:
                        results.append(None)
                        continue
                    results.append(inspect(child))
                result = True if True in results else None if None in results else False
        except (OSError, subprocess.CalledProcessError):
            result = None
        finally:
            visiting.remove(path)
        memo[path] = result
        return result

    return inspect(Path(provider))
