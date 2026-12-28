"""Verifica offline degli archivi fittizi tramite il motore estratto dai veri EXE."""
from email.message import EmailMessage
from email import policy
from pathlib import Path
import json
import os
import subprocess
import sys
import time
import hashlib

root=Path(sys.argv[1]).resolve()
mode=sys.argv[2]
pointer=root/'data'/'runtime'/'engine_path.txt'
engine=Path(pointer.read_text('utf-16').strip())
assert root in engine.parents and engine.name=='LP_PEC_ENGINE.exe' and engine.is_file()
env={**os.environ,'LP_PEC_NO_AUTO_SYNC':'1','PYTHONIOENCODING':'utf-8',
     'LP_PEC_LAUNCHER':str(root/'LP_PEC_FACILE.exe'),
     'LP_PEC_ENGINE_FILE':str(engine),'LP_PEC_READER_FILE':str(engine.parent/'LP_LEGGI_LE_MIE_PEC.exe')}
source=root/'sorgente-collaudo.eml'
expected=root/'dati-collaudo.json'
accounts=root/'data'/'accounts.json'
prefs=root/'data'/'sentinella-impostazioni.txt'
if mode=='seed':
    m=EmailMessage(policy=policy.SMTP)
    m['From']='collaudo@example.invalid'
    m['To']='destinatario@example.invalid'
    m['Subject']='PEC fittizia · collaudo aggiornamento'
    m['Message-ID']='<verifica-aggiornamento@example.invalid>'
    m.set_content('Messaggio sintetico: nessuna PEC reale.')
    m.add_attachment(b'COLLAUDO',maintype='application',subtype='octet-stream',filename='test.bin')
    source.write_bytes(m.as_bytes())
    # No server configured. The test must not send or contact any mailbox.
    accounts.write_text(json.dumps([{'id':'test','email':'collaudo@example.invalid','imap':'','auto':False,'secret':'SEGNAPOSTO-NON-UNA-PASSWORD'}]),encoding='utf-8')
    prefs.write_bytes(b'PREFERENZE DI COLLAUDO')
    expected.write_text(json.dumps({f.name:hashlib.sha256(f.read_bytes()).hexdigest() for f in (source,accounts,prefs)}))
else:
    for f in (source,accounts,prefs):
        assert hashlib.sha256(f.read_bytes()).hexdigest()==json.loads(expected.read_text())[f.name],f.name
p=subprocess.Popen([str(engine),str(root)],stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=subprocess.PIPE,encoding='utf-8',text=True,env=env,creationflags=subprocess.CREATE_NO_WINDOW)
def call(method,args=None):
    p.stdin.write(json.dumps({'method':method,'args':args or {}})+'\n');p.stdin.flush()
    reply=json.loads(p.stdout.readline())
    assert reply['ok'],reply
    return reply['data']
try:
    if mode=='seed':
        call('import',{'paths':[str(source)],'account':'test','folder':'Posta in arrivo'})
        for _ in range(300):
            j=call('state')['job']
            if not j['running']:
                assert not j['errors'],j
                break
            time.sleep(.1)
        else:
            raise TimeoutError('Importazione')
    rows=call('list',{'account':'test'})
    assert rows['total']==1,rows['total']
    saved=root/'copia-collaudo.eml'
    call('save_eml',{'id':rows['rows'][0]['id'],'path':str(saved)})
    assert saved.read_bytes()==source.read_bytes()
    call('quit')
    assert p.wait(30)==0
    print('Archivio reale di prova: EML, allegato, account e impostazioni verificati',mode)
finally:
    if p.poll() is None:p.kill();p.wait()
