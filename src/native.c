#define UNICODE
#define _UNICODE
#include <windows.h>
#include <commdlg.h>
#include <shellapi.h>
#include <wchar.h>
#include <wctype.h>
#include <stdio.h>

#define DISKS 100
#define REFRESH 101
#define ISO_LIST 102
#define ADD 103
#define REMOVE 104
#define VENTOY 105
#define INSTALL 106
#define COPY 107
#define LINKS 108
#define WIN10 109
#define WIN11 110
#define UBUNTU 111
#define KASPERSKY 112
#define WINPE 113
static HWND mainwin, disks, images, status, ventoy;
static HFONT font;
static WCHAR executable[MAX_PATH];
static void msg(const WCHAR *s, UINT type) { MessageBoxW(mainwin,s,L"AdminUSB",type); }
static HWND control(const WCHAR *cls,const WCHAR *text,DWORD style,int x,int y,int w,int h,int id) {
 HWND c=CreateWindowExW(0,cls,text,WS_CHILD|WS_VISIBLE|style,x,y,w,h,mainwin,(HMENU)(INT_PTR)id,GetModuleHandleW(NULL),NULL);
 if(c) SendMessageW(c,WM_SETFONT,(WPARAM)font,TRUE); return c;
}
static void refresh(void) {
 WCHAR drives[512], *p, label[MAX_PATH], line[512];
 SendMessageW(disks,CB_RESETCONTENT,0,0);
 if (!GetLogicalDriveStringsW(512,drives)) return;
 for(p=drives;*p;p+=wcslen(p)+1) {
  if(GetDriveTypeW(p)!=DRIVE_REMOVABLE) continue;
  label[0]=0; GetVolumeInformationW(p,label,MAX_PATH,NULL,NULL,NULL,NULL,0);
  ULARGE_INTEGER total={0},freebytes={0}; GetDiskFreeSpaceExW(p,NULL,&total,&freebytes);
  swprintf(line,512,L"%ls   %ls   %.1f GB",p,label,(double)total.QuadPart/1073741824.0);
  int i=(int)SendMessageW(disks,CB_ADDSTRING,0,(LPARAM)line); SendMessageW(disks,CB_SETITEMDATA,i,(LPARAM)p[0]);
 }
 if(SendMessageW(disks,CB_GETCOUNT,0,0)>0) SendMessageW(disks,CB_SETCURSEL,0,0);
}
static void pick_ventoy(void) {
 OPENFILENAMEW of={0}; WCHAR path[MAX_PATH]=L"";
 of.lStructSize=sizeof(of); of.hwndOwner=mainwin; of.lpstrFilter=L"Ventoy2Disk.exe\0Ventoy2Disk.exe\0\0"; of.lpstrFile=path; of.nMaxFile=MAX_PATH; of.Flags=OFN_FILEMUSTEXIST|OFN_PATHMUSTEXIST|OFN_NOCHANGEDIR; of.lpstrTitle=L"Выберите Ventoy2Disk.exe из распакованного архива Ventoy";
 if(GetOpenFileNameW(&of)) { if(_wcsicmp(wcsrchr(path,L'\\') ? wcsrchr(path,L'\\')+1 : path,L"Ventoy2Disk.exe")) {msg(L"Выберите именно Ventoy2Disk.exe.",MB_ICONWARNING);return;} wcscpy(executable,path); SetWindowTextW(ventoy,path); }
}
static void add_iso(void) {
 WCHAR path[MAX_PATH]=L""; OPENFILENAMEW of={0};
 of.lStructSize=sizeof(of); of.hwndOwner=mainwin; of.lpstrFilter=L"ISO образы (*.iso)\0*.iso\0\0"; of.lpstrFile=path; of.nMaxFile=MAX_PATH; of.Flags=OFN_FILEMUSTEXIST|OFN_PATHMUSTEXIST|OFN_NOCHANGEDIR; of.lpstrTitle=L"Выберите ISO-образ";
 if(GetOpenFileNameW(&of)) { const WCHAR *ext=wcsrchr(path,L'.'); if(!ext || _wcsicmp(ext,L".iso")) {msg(L"Выберите файл .iso",MB_ICONWARNING);return;} if(SendMessageW(images,LB_FINDSTRINGEXACT,(WPARAM)-1,(LPARAM)path)==LB_ERR) SendMessageW(images,LB_ADDSTRING,0,(LPARAM)path); }
}
static void launch_ventoy(void) {
 if(!executable[0]) {msg(L"Сначала выберите Ventoy2Disk.exe.",MB_ICONWARNING);return;}
 if(MessageBoxW(mainwin,L"Откроется официальный Ventoy. В нём снова проверьте диск по модели и размеру. Установка удалит ВСЕ данные с выбранного в Ventoy диска. После установки вернитесь сюда и обновите список дисков.",L"Внимание",MB_OKCANCEL|MB_ICONWARNING)!=IDOK) return;
 HINSTANCE r=ShellExecuteW(mainwin,L"runas",executable,NULL,NULL,SW_SHOWNORMAL);
 if((INT_PTR)r<=32) msg(L"Не удалось запустить Ventoy. Проверьте распакованный архив и права администратора.",MB_ICONERROR);
}
static void copy_images(void) {
 int sel=(int)SendMessageW(disks,CB_GETCURSEL,0,0), n=(int)SendMessageW(images,LB_GETCOUNT,0,0); WCHAR root[]=L"X:\\",label[MAX_PATH], path[MAX_PATH], dest[MAX_PATH], message[1024]; DWORD serial=0, current=0;
 if(sel==CB_ERR || !n) {msg(L"Выберите флешку и добавьте хотя бы один ISO.",MB_ICONWARNING);return;}
 root[0]=(WCHAR)SendMessageW(disks,CB_GETITEMDATA,sel,0);
 if(GetDriveTypeW(root)!=DRIVE_REMOVABLE || !GetVolumeInformationW(root,label,MAX_PATH,&serial,NULL,NULL,NULL,0) || _wcsicmp(label,L"Ventoy")) {msg(L"Раздел не распознан как съёмный диск с меткой Ventoy. Сначала установите Ventoy и обновите список. Проверьте букву диска.",MB_ICONWARNING);return;}
 for(int i=0;i<n;i++) {
  SendMessageW(images,LB_GETTEXT,i,(LPARAM)path);
  if((path[1]==L':' && towupper(path[0])==towupper(root[0]))) {msg(L"Исходный ISO находится на выбранной флешке.",MB_ICONWARNING);return;}
  WCHAR *base=wcsrchr(path,L'\\'); base=base?base+1:path;
  if(wcslen(root)+wcslen(base)>=MAX_PATH){msg(L"Имя файла слишком длинное.",MB_ICONWARNING);return;}
  wcscpy(dest,root); wcscat(dest,base);
  if(GetFileAttributesW(dest)!=INVALID_FILE_ATTRIBUTES) {msg(L"На флешке уже есть файл с таким именем. Переименуйте ISO или удалите его с флешки.",MB_ICONWARNING);return;}
  for(int j=0;j<i;j++){WCHAR p2[MAX_PATH];SendMessageW(images,LB_GETTEXT,j,(LPARAM)p2);WCHAR *b2=wcsrchr(p2,L'\\');if(!_wcsicmp(base,b2?b2+1:p2)){msg(L"В списке есть ISO с одинаковыми именами.",MB_ICONWARNING);return;}}
 }
 swprintf(message,1024,L"Скопировать %d ISO в %ls (метка Ventoy)? Не извлекайте флешку до завершения.",n,root);
 if(MessageBoxW(mainwin,message,L"Подтверждение",MB_OKCANCEL|MB_ICONQUESTION)!=IDOK) return;
 for(int i=0;i<n;i++) {
  if(GetDriveTypeW(root)!=DRIVE_REMOVABLE || !GetVolumeInformationW(root,label,MAX_PATH,&current,NULL,NULL,NULL,0) || current!=serial || _wcsicmp(label,L"Ventoy")) {msg(L"Флешка изменилась или отключена. Копирование остановлено.",MB_ICONERROR);return;}
  SendMessageW(images,LB_GETTEXT,i,(LPARAM)path); WCHAR *base=wcsrchr(path,L'\\'); wcscpy(dest,root); wcscat(dest,base?base+1:path);
  SetWindowTextW(status,L"Копирование... Окно может временно не отвечать. Не извлекайте флешку."); UpdateWindow(status);
  if(!CopyFileW(path,dest,TRUE)){swprintf(message,1024,L"Не удалось скопировать файл. Код Windows: %lu. Проверьте флешку и свободное место.",GetLastError());SetWindowTextW(status,L"Ошибка копирования.");msg(message,MB_ICONERROR);return;}
 }
 SetWindowTextW(status,L"Копирование завершено. Перед использованием безопасно извлеките флешку."); msg(L"ISO скопированы. Проверяйте их контрольные суммы и загрузку отдельно.",MB_ICONINFORMATION);
}
static LRESULT CALLBACK windowproc(HWND h,UINT m,WPARAM w,LPARAM l) {
 switch(m){
 case WM_CREATE:
  mainwin=h; font=(HFONT)GetStockObject(DEFAULT_GUI_FONT);
  control(L"STATIC",L"1. Выберите раздел USB-флешки:",0,20,18,600,22,0);
  disks=control(L"COMBOBOX",L"",CBS_DROPDOWNLIST|WS_VSCROLL,20,43,490,240,DISKS);
  control(L"BUTTON",L"Обновить",0,520,43,140,26,REFRESH);
  control(L"STATIC",L"2. Выберите распакованный Ventoy2Disk.exe:",0,20,83,600,22,0);
  ventoy=control(L"EDIT",L"Ventoy не выбран",ES_READONLY|WS_BORDER|ES_AUTOHSCROLL,20,108,490,26,0);
  control(L"BUTTON",L"Выбрать...",0,520,108,140,26,VENTOY);
  control(L"BUTTON",L"Открыть Ventoy для подготовки флешки",0,20,143,400,31,INSTALL);
  control(L"STATIC",L"ВНИМАНИЕ: установка Ventoy удаляет все данные с выбранного диска!",0,20,182,660,24,0);
  control(L"STATIC",L"3. Добавьте свои ISO (по одному):",0,20,212,600,22,0);
  images=control(L"LISTBOX",L"",LBS_NOTIFY|WS_BORDER|WS_VSCROLL|WS_HSCROLL,20,238,640,175,ISO_LIST);
  SendMessageW(images,LB_SETHORIZONTALEXTENT,1200,0);
  control(L"BUTTON",L"Добавить ISO",0,20,422,160,30,ADD);
  control(L"BUTTON",L"Убрать выбранный",0,190,422,180,30,REMOVE);
  control(L"BUTTON",L"Скопировать ISO на флешку",0,20,469,280,34,COPY);
  control(L"BUTTON",L"Скачать Ventoy",0,310,469,150,34,LINKS);
  control(L"BUTTON",L"Windows 10",0,20,516,118,28,WIN10);
  control(L"BUTTON",L"Windows 11",0,145,516,118,28,WIN11);
  control(L"BUTTON",L"Ubuntu",0,270,516,118,28,UBUNTU);
  control(L"BUTTON",L"Kaspersky",0,395,516,118,28,KASPERSKY);
  control(L"BUTTON",L"WinPE",0,520,516,118,28,WINPE);
  status=control(L"STATIC",L"Подготовьте флешку через Ventoy, затем обновите список и скопируйте ISO.",0,20,553,650,40,0);
  refresh();return 0;
 case WM_COMMAND:
  switch(LOWORD(w)){
   case REFRESH:refresh();break; case VENTOY:pick_ventoy();break; case INSTALL:launch_ventoy();break; case ADD:add_iso();break;
   case REMOVE:{int i=(int)SendMessageW(images,LB_GETCURSEL,0,0);if(i!=LB_ERR) SendMessageW(images,LB_DELETESTRING,i,0);break;}
   case COPY:copy_images();break;
   case LINKS:ShellExecuteW(h,L"open",L"https://github.com/ventoy/Ventoy/releases",NULL,NULL,SW_SHOWNORMAL);break;
   case WIN10:ShellExecuteW(h,L"open",L"https://www.microsoft.com/software-download/windows10ISO",NULL,NULL,SW_SHOWNORMAL);break;
   case WIN11:ShellExecuteW(h,L"open",L"https://www.microsoft.com/software-download/windows11",NULL,NULL,SW_SHOWNORMAL);break;
   case UBUNTU:ShellExecuteW(h,L"open",L"https://ubuntu.com/download/desktop",NULL,NULL,SW_SHOWNORMAL);break;
   case KASPERSKY:ShellExecuteW(h,L"open",L"https://www.kaspersky.com/downloads/free-rescue-disk",NULL,NULL,SW_SHOWNORMAL);break;
   case WINPE:ShellExecuteW(h,L"open",L"https://learn.microsoft.com/windows-hardware/manufacture/desktop/winpe-create-usb-bootable-drive",NULL,NULL,SW_SHOWNORMAL);break;
  } return 0;
 case WM_DESTROY:PostQuitMessage(0);return 0;
 }
 return DefWindowProcW(h,m,w,l);
}
int WINAPI WinMain(HINSTANCE instance,HINSTANCE prev,LPSTR cmd,int show) {
 WNDCLASSW wc={0}; wc.lpfnWndProc=windowproc; wc.hInstance=instance; wc.lpszClassName=L"AdminUSBWindow"; wc.hCursor=LoadCursor(NULL,IDC_ARROW); wc.hbrBackground=(HBRUSH)(COLOR_BTNFACE+1);
 if(!RegisterClassW(&wc)){MessageBoxW(NULL,L"Cannot register window class",L"AdminUSB",MB_ICONERROR);return 1;}
 HWND h=CreateWindowExW(0,wc.lpszClassName,L"AdminUSB — мультизагрузочная флешка",WS_OVERLAPPED|WS_CAPTION|WS_SYSMENU|WS_MINIMIZEBOX,CW_USEDEFAULT,CW_USEDEFAULT,700,650,NULL,NULL,instance,NULL);
 if(!h){MessageBoxW(NULL,L"Cannot create window",L"AdminUSB",MB_ICONERROR);return 1;}
 ShowWindow(h,show);UpdateWindow(h);MSG m;while(GetMessageW(&m,NULL,0,0)>0){TranslateMessage(&m);DispatchMessageW(&m);}return (int)m.wParam;
}
