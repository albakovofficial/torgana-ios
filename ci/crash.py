"""Почему приложение закрылось: последний отчёт симулятора коротко — причина и чем был занят поток (для журнала сборки)."""
import glob, json, os

found = sorted(glob.glob(os.path.expanduser('~/Library/Logs/DiagnosticReports/**/Torgana*.ips'), recursive=True), key=os.path.getmtime)
if not found:
    print('отчёта о падении нет')
    raise SystemExit
text = open(found[-1], encoding='utf-8').read()
d = json.loads(text[text.index('\n') + 1:])
print('ПАДЕНИЕ:', d.get('exception'), d.get('termination'))
for v in (d.get('asi') or {}).values():
    print('сообщение:', ' | '.join(v)[:900])
images = d.get('usedImages', [])
show = lambda fs: [f"  {images[f['imageIndex']].get('name', '?') if f.get('imageIndex', -1) < len(images) else '?'}: {f.get('symbol', hex(f.get('imageOffset', 0)))[:170]}" for f in fs[:28]]
if d.get('lastExceptionBacktrace'):
    print('исключение брошено:', *show(d['lastExceptionBacktrace']), sep='\n')
t = d['threads'][d.get('faultingThread', 0)]
print('поток', t.get('name') or t.get('queue') or d.get('faultingThread'), *show(t['frames']), sep='\n')
