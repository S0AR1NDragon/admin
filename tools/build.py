"""Cross-compile the native Windows x64 GUI with Zig."""
import pathlib
import subprocess
import sys
root = pathlib.Path(__file__).resolve().parent.parent
zig = sys.argv[1] if len(sys.argv) > 1 else 'zig'
out = root / 'release/AdminUSB.exe'
out.parent.mkdir(exist_ok=True)
subprocess.run([zig, 'cc', '-target', 'x86_64-windows-gnu', '-Os',
                '-Wl,--subsystem,windows', str(root / 'src/native.c'),
                '-o', str(out), '-luser32', '-lcomdlg32', '-lshell32', '-lgdi32'], check=True)
print(out)
