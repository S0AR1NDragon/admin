"""Build the standalone Windows launcher with a Zig cross compiler."""
import base64
import pathlib
import subprocess
import sys
import tempfile
root = pathlib.Path(__file__).resolve().parent.parent
script = (root / 'src/app.ps1').read_text(encoding='utf-8')
encoded = base64.b64encode(script.encode('utf-16le')).decode('ascii')
if len(encoded) > 30000:
    raise SystemExit('PowerShell command is too long for CreateProcessW')
source = r'''#include <windows.h>
#include <wchar.h>
int WINAPI WinMain(HINSTANCE a,HINSTANCE b,LPSTR c,int d) {
  WCHAR sys[MAX_PATH], exe[MAX_PATH], cmd[32768];
  STARTUPINFOW si={0}; PROCESS_INFORMATION pi={0}; DWORD code=1;
  if (!GetSystemDirectoryW(sys, MAX_PATH)) return 1;
  if (swprintf(exe, MAX_PATH, L"%ls\\WindowsPowerShell\\v1.0\\powershell.exe", sys)<0) return 1;
  if (swprintf(cmd, 32768, L"\"%ls\" -NoProfile -ExecutionPolicy Bypass -EncodedCommand %hs", exe, ENCODED)<0) return 1;
  si.cb=sizeof(si); si.dwFlags=STARTF_USESHOWWINDOW; si.wShowWindow=SW_HIDE;
  if (!CreateProcessW(exe,cmd,NULL,NULL,FALSE,CREATE_NO_WINDOW,NULL,NULL,&si,&pi)) {
    MessageBoxW(NULL,L"Cannot start Windows PowerShell.",L"Admin USB",MB_ICONERROR); return 1;
  }
  WaitForSingleObject(pi.hProcess,INFINITE); GetExitCodeProcess(pi.hProcess,&code);
  CloseHandle(pi.hThread); CloseHandle(pi.hProcess); return (int)code;
}
'''.replace('ENCODED', '"'+encoded+'"')
zig = sys.argv[1] if len(sys.argv)>1 else 'zig'
out = root / 'release/AdminUSB.exe'
out.parent.mkdir(exist_ok=True)
with tempfile.TemporaryDirectory() as tmp:
    c=pathlib.Path(tmp)/'launcher.c'; c.write_text(source,encoding='utf-8')
    subprocess.run([zig,'cc','-target','x86_64-windows-gnu','-Os','-Wl,--subsystem,windows',str(c),'-o',str(out),'-luser32'],check=True)
print(out)
