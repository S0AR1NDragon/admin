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
static void error(const WCHAR *message) {
  MessageBoxW(NULL, message, L"AdminUSB", MB_OK | MB_ICONERROR);
}
int WINAPI WinMain(HINSTANCE a,HINSTANCE b,LPSTR c,int d) {
  WCHAR sys[MAX_PATH], exe[MAX_PATH], cmd[32768], temp[MAX_PATH], log[MAX_PATH], message[1024];
  STARTUPINFOW si={0}; PROCESS_INFORMATION pi={0}; DWORD code=1; HANDLE h, input;
  SECURITY_ATTRIBUTES sa={sizeof(sa),NULL,TRUE};
  if (!GetSystemDirectoryW(sys, MAX_PATH) || wcslen(sys) + 50 >= MAX_PATH) {
    error(L"Cannot find Windows system directory."); return 1;
  }
  wcscpy(exe,sys); wcscat(exe,L"\\WindowsPowerShell\\v1.0\\powershell.exe");
  wcscpy(cmd,L"\""); wcscat(cmd,exe); wcscat(cmd,L"\" -NoProfile -ExecutionPolicy Bypass -EncodedCommand ");
  if (!MultiByteToWideChar(CP_UTF8,0,ENCODED,-1,cmd+wcslen(cmd),32768-(int)wcslen(cmd))) {
    error(L"Cannot prepare PowerShell command."); return 1;
  }
  if (!GetTempPathW(MAX_PATH,temp) || !GetTempFileNameW(temp,L"aus",0,log)) {
    error(L"Cannot create diagnostic log in the temporary directory."); return 1;
  }
  h=CreateFileW(log,GENERIC_WRITE,FILE_SHARE_READ,&sa,TRUNCATE_EXISTING,FILE_ATTRIBUTE_NORMAL,NULL);
  if (h==INVALID_HANDLE_VALUE) { error(L"Cannot open diagnostic log."); return 1; }
  input=CreateFileW(L"NUL",GENERIC_READ,FILE_SHARE_READ | FILE_SHARE_WRITE,&sa,OPEN_EXISTING,0,NULL);
  if (input==INVALID_HANDLE_VALUE) { CloseHandle(h); error(L"Cannot open NUL input."); return 1; }
  si.cb=sizeof(si); si.dwFlags=STARTF_USESHOWWINDOW | STARTF_USESTDHANDLES; si.wShowWindow=SW_HIDE;
  si.hStdOutput=h; si.hStdError=h; si.hStdInput=input;
  if (!CreateProcessW(exe,cmd,NULL,NULL,TRUE,CREATE_NO_WINDOW,NULL,NULL,&si,&pi)) {
    swprintf(message,1024,L"Cannot start Windows PowerShell. Windows error: %lu",GetLastError());
    CloseHandle(input); CloseHandle(h); error(message); return 1;
  }
  WaitForSingleObject(pi.hProcess,INFINITE); GetExitCodeProcess(pi.hProcess,&code);
  CloseHandle(pi.hThread); CloseHandle(pi.hProcess); CloseHandle(input); CloseHandle(h);
  if (code != 0) {
    swprintf(message,1024,L"AdminUSB could not start (exit code %lu). Diagnostic log:\n%ls",code,log);
    error(message);
  } else { DeleteFileW(log); }
  return (int)code;
}
'''.replace('ENCODED', '"'+encoded+'"')
zig = sys.argv[1] if len(sys.argv)>1 else 'zig'
out = root / 'release/AdminUSB.exe'
out.parent.mkdir(exist_ok=True)
with tempfile.TemporaryDirectory() as tmp:
    c=pathlib.Path(tmp)/'launcher.c'; c.write_text(source,encoding='utf-8')
    subprocess.run([zig,'cc','-target','x86_64-windows-gnu','-Os','-Wl,--subsystem,windows',str(c),'-o',str(out),'-luser32'],check=True)
print(out)
