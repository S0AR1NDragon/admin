"""Temporary local preview for downloading the built Windows executable."""
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path

EXE = Path(__file__).resolve().parent.parent / 'release' / 'AdminUSB.exe'
PAGE = '''<!doctype html><html lang="ru"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>Скачать AdminUSB</title><style>body{font:18px system-ui;max-width:680px;margin:10vh auto;padding:24px;line-height:1.55;color:#17213a}a{display:inline-block;padding:14px 24px;background:#275de5;color:white;border-radius:8px;text-decoration:none;font-weight:700}.warning{padding:16px;background:#fff2d6;border-radius:8px}</style><h1>AdminUSB для Windows</h1><p>Программа для подготовки мультизагрузочных флешек.</p><p><a href="/AdminUSB.exe" download>Скачать AdminUSB.exe</a></p><p>После скачивания запустите файл от имени администратора. Отдельно потребуется распакованный официальный Ventoy.</p><p class="warning"><strong>Внимание:</strong> данные на выбранных флешках будут удалены. Программа ещё не проверена на реальных флешках: сначала используйте пустую тестовую флешку.</p></html>'''.encode()
class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == '/':
            data, content_type = PAGE, 'text/html; charset=utf-8'
        elif self.path == '/AdminUSB.exe' and EXE.is_file():
            data, content_type = EXE.read_bytes(), 'application/octet-stream'
        else:
            self.send_error(404); return
        self.send_response(200)
        self.send_header('Content-Type', content_type)
        self.send_header('Content-Length', str(len(data)))
        if self.path == '/AdminUSB.exe': self.send_header('Content-Disposition', 'attachment; filename="AdminUSB.exe"')
        self.end_headers(); self.wfile.write(data)
HTTPServer(('0.0.0.0', 8080), Handler).serve_forever()
