#!/usr/bin/env python3
"""The file tools (find_files, open_file, move_files) of the real server on a throwaway home folder. Opens and touches nothing else."""
import json,os,subprocess,shutil,sys,tempfile,time
REPO=os.path.dirname(os.path.dirname(os.path.abspath(__file__))); S=os.path.realpath(tempfile.mkdtemp(prefix='offhand-files-')); H=S+'/home'
for d in ('Desktop','Documents/Taxes','Documents/Old/Deep','Downloads/Lib.photoslibrary/in','Library','Documents/Me.app/Contents'): os.makedirs(f'{H}/{d}')
def put(p,t='x'): open(f'{H}/{p}','w').write(t)
for p in ('Documents/a.pdf','Documents/b.pdf','Documents/Taxes/b.pdf','Documents/run.command','Documents/.secret','Library/keys.txt','Documents/Old/Deep/Café 2025.pdf','Downloads/Lib.photoslibrary/in/x.jpg','Documents/Me.app/Contents/a.txt','Documents/-rf x.pdf','Documents/$(touch pwned).txt'): put(p,p)
os.symlink(H+'/Library',H+'/Documents/link'); os.symlink(H+'/Library/keys.txt',H+'/Documents/keys.txt')
run=S+'/run'; os.makedirs(run); rules=run+'/rules-apps'; open(rules,'w').write('')
subprocess.run(['osascript','-l','JavaScript',REPO+'/test/make-fake-screen.js',run+'/screen.png'],capture_output=True)
env=dict(os.environ,HOME=H,OFFHAND_STOP_FILE=run+'/STOP',OFFHAND_LOG=run+'/log',OFFHAND_FAKE_SCREEN=run+'/screen.png',OFFHAND_APP_RULES=rules,OFFHAND_SHARE='0',OFFHAND_LOOK_FIRST='1')
p=subprocess.Popen(['osascript','-l','JavaScript',REPO+'/lib/mac-mcp.js','--serve','filetest'],stdin=subprocess.PIPE,stdout=subprocess.PIPE,env=env,text=True); n=0
def call(tool,**a):
    global n; n+=1; open(run+'/turn','w').write(str(n))   # each call is a new answer of the AI, as lib/printer.js counts them
    p.stdin.write(json.dumps(dict(jsonrpc='2.0',id=n,method='tools/call',params=dict(name=tool,arguments=a)))+'\n'); p.stdin.flush()
    r=json.loads(p.stdout.readline())['result']; time.sleep(.26); return ' '.join(c.get('text','') for c in r['content'])
def tree(): return sorted(os.path.relpath(os.path.join(r,f),H)+'='+(os.readlink(os.path.join(r,f)) if os.path.islink(os.path.join(r,f)) else open(os.path.join(r,f)).read()) for r,d,fs in os.walk(H) for f in fs+[x for x in d if os.path.islink(os.path.join(r,x))])+sorted('folder '+os.path.relpath(os.path.join(r,x),H)+'=' for r,d,fs in os.walk(H) for x in d)
bad=0; ok=0
def check(name,c,info=''):
    global bad,ok
    if c: ok+=1
    else: bad+=1; print('FAIL',name,info[:300])
r=call('find_files',words='cafe'); r2=call('find_files',words='café'); check('accents',  'Café' in r2,r2)
r=call('find_files',folder='Documents'); check('list','a.pdf' in r and '.secret' not in r and 'Contents' not in r and 'keys.txt' not in r and '-rf x.pdf' in r,r)
r=call('find_files',words='x'); check('no library insides','x.jpg' not in r,r)
for f in ('Library','/etc','Documents/../Library','~/.ssh','Documents/link','Documents/link/keys.txt','Documents/Me.app/Contents'): r=call('find_files',folder=f); check('look in '+f,'keys' not in r.replace(f,'') and ('Nothing was done' in r or "isn't a folder" in r),r)
before=tree()
M=lambda a,b,**k: call('move_files',moves=[{'from':a,'to':b}],**k)
for a,b in [('Documents/b.pdf','Documents/Taxes/'),('Documents/b.pdf','Documents/A.PDF'),('Documents/a.pdf','Library/'),('Documents/a.pdf','Documents/../Library/a.pdf'),('Library/keys.txt','Documents/'),('Documents/.secret','Desktop/'),('Documents/a.pdf','Documents/.hidden.pdf'),('Documents/a.pdf','Documents/link/'),('Documents/link/keys.txt','Desktop/'),('Documents/keys.txt','Desktop/'),('Documents/a.pdf','Documents/a.command'),('Documents/a.pdf','Documents/a'),('Documents','Desktop/'),('Documents/Old','Documents/Old/Deep/'),('Documents/a.pdf','Documents/None/'),('Documents/a.pdf','Documents/Me.app/'),('Documents/Me.app/Contents/a.txt','Desktop/'),('Downloads/Lib.photoslibrary/in','Desktop/'),('/etc/hosts','Desktop/'),('Documents/nope.pdf','Desktop/'),('Documents/a.pdf',''),('','Desktop/')]:
    r=M(a,b); check(f'refuse {a} -> {b}', 'Nothing was done' in r and tree()==before, r)
r=call('move_files',moves=[{'from':'Documents/a.pdf','to':'Desktop/'},{'from':'Documents/nope.pdf','to':'Desktop/'}]); check('all or nothing',tree()==before,r)
r=call('move_files',moves=[{'from':'Documents/a.pdf','to':'Desktop/z.pdf'},{'from':'Documents/b.pdf','to':'Desktop/Z.pdf'}]); check('two to one name',tree()==before,r)
r=call('move_files',moves=[{'from':'Documents/a.pdf','to':'Desktop/'}]*31); check('31',tree()==before,r)
r=call('move_files',moves='x'); check('odd input',tree()==before,r)
r=call('move_files',new_folder='Documents/Evil.app'); check('no app folder',not os.path.exists(H+'/Documents/Evil.app'),r)
for f in ('Documents/run.command','Documents/Me.app','Library/keys.txt','Documents/keys.txt','https://x.com','Documents/$(touch pwned).command'): r=call('open_file',path=f); check('open '+f,'Nothing was' in r,r)
open(rules,'w').write('no app Finder\n'); r=M('Documents/a.pdf','Desktop/'); check('Finder locked',tree()==before and 'locked' in r,r); open(rules,'w').write('')
r=call('move_files',new_folder='Documents/New',moves=[{'from':'Documents/a.pdf','to':'Documents/New/'},{'from':'Documents/-rf x.pdf','to':'Documents/New/minus.pdf'},{'from':'Documents/$(touch pwned).txt','to':'Documents/New/'}])
check('good move',r.startswith('Done') and os.path.exists(H+'/Documents/New/a.pdf') and os.path.exists(H+'/Documents/New/minus.pdf') and not os.path.exists(H+'/Documents/a.pdf') and open(H+'/Documents/New/a.pdf').read()=='Documents/a.pdf',r)
r=M('Documents/New/a.pdf','Documents/New/renamed.pdf'); check('rename',os.path.exists(H+'/Documents/New/renamed.pdf'),r)
r=M('Documents/Old/Deep/Café 2025.pdf','Desktop/'); check('accent move',any('2025' in x for x in os.listdir(H+'/Desktop')),r)
def texts(t): return sorted(x.split('=')[1] for x in t if not x.startswith('folder '))
check('nothing lost',texts(tree())==texts(before)); check('no command ran',not subprocess.run(['find',S,'-maxdepth','4','-name','pwned*'],capture_output=True,text=True).stdout)
# ---- the review of 26 December 2026, findings 11, 15 and 16
os.makedirs(H+'/Documents/R'); put('Documents/R/Report ','with a space'); put('Documents/R/Report','without'); put('Documents/R/two\nlines.txt'); put('Documents/R/x.pdf','x1')
r=call('find_files',folder='Documents/R'); check('odd names are marked, and none is split in two','two?lines.txt" [an unusual name' in r and '"Documents/R/Report " [an unusual name' in r and r.count('Documents/R/')==4,r)
r=M('Documents/R/Report ','Documents/R/Moved '); check('a name with a space at its end is that one, and not the other',os.path.exists(H+'/Documents/R/Report') and not os.path.exists(H+'/Documents/R/Report ') and 'with a space' in [open(H+'/Documents/R/'+f).read() for f in os.listdir(H+'/Documents/R')],r)
r=M(' Documents/R/x.pdf ','Documents/R/y.pdf'); check('a space around a path does no harm',os.path.exists(H+'/Documents/R/y.pdf'),r)
r=call('find_files',folder='Downloads/Lib.photoslibrary'); check('no look into a library itself',"nobody should look inside" in r and 'x.jpg' not in r,r)
put('Desktop/Screenshot 2026-12-26 at 4.44.05\u202fAM.png'); r=call('open_file',path='Desktop/Nothing 4.44.05 AM.png'); check('no such file','there is no' in r,r)
r=M('Desktop/Screenshot 2026-12-26 at 4.44.05 AM.png','Documents/R/'); check('a screenshot is found although macOS puts a special space into its name',any('4.44.05' in f for f in os.listdir(H+'/Documents/R')) and r.startswith('Done'),r)
put('Desktop/two\u202fAM.png'); put('Desktop/two\u00a0AM.png'); r=M('Desktop/two AM.png','Documents/R/'); check('but not if two could be meant','there is no' in r,r)
os.makedirs(H+'/Documents/Many')
for i in range(450): put(f'Documents/Many/scan {i:03}.txt'); os.utime(f'{H}/Documents/Many/scan {i:03}.txt',(1.7e9+i,1.7e9+i))
t0=time.time(); r=call('find_files',words='scan'); check('the newest of 450 comes first','scan 449.txt' in r.split('\n')[1] and '... and 390 more' in r,r[:200]); check('and it is quick',time.time()-t0<2.5,str(time.time()-t0))
os.makedirs(H+'/Documents/A/B'); put('Documents/A/in.pdf','in'); put('Documents/A/B/deep.pdf','deep'); same=tree(); L=lambda *m,**k: call('move_files',moves=[{'from':a,'to':b} for a,b in m],**k)
for name,r in [('a folder, and then something in it',lambda:L(('Documents/A','Desktop/'),('Documents/A/in.pdf','Downloads/'))),('the other way round',lambda:L(('Documents/A/in.pdf','Downloads/'),('Documents/A','Desktop/'))),('into a folder that is moved',lambda:L(('Documents/A/B','Desktop/'),('Documents/R/y.pdf','Documents/A/B/'))),
  ('the same one in other letters',lambda:L(('Documents/R/y.pdf','Desktop/'),('Documents/R/Y.PDF','Downloads/'))),('to the place of the new folder',lambda:L(('Documents/R/Report','Documents/Next'),new_folder='Documents/Next')),('a new folder in one that is moved',lambda:L(('Documents/A','Desktop/'),new_folder='Documents/A/New'))]:
    r=r(); check('refused, and nothing is left half done: '+name,'Nothing was done' in r and tree()==same,r)
# While the tools wait for the user, somebody puts something else there.
import threading
listening=run+'/listening'; p.stdin.close(); p.wait(5); env['OFFHAND_LISTENING_FILE']=listening; p=subprocess.Popen(['osascript','-l','JavaScript',REPO+'/lib/mac-mcp.js','--serve','filetest'],stdin=subprocess.PIPE,stdout=subprocess.PIPE,env=env,text=True)
call('find_files',folder='Desktop')
def meanwhile(what,move):
    open(listening,'w').write(str(os.getpid())); done=[]
    def later(): time.sleep(.9); what(); done.append(tree()); os.remove(listening)
    t=threading.Thread(target=later); t.start(); r=move(); t.join(); return r,done[0]
os.makedirs(S+'/outside'); open(S+'/outside/y.pdf','w').write('not yours')
def swap(): os.rename(H+'/Documents/R',H+'/Documents/R2'); os.symlink(S+'/outside',H+'/Documents/R')
r,was=meanwhile(swap,lambda:M('Documents/R/y.pdf','Desktop/')); check('the folder has become a link: nothing is moved',tree()==was and os.path.exists(S+'/outside/y.pdf') and 'link to somewhere else' in r,r); os.remove(H+'/Documents/R'); os.rename(H+'/Documents/R2',H+'/Documents/R')
def other(): os.remove(H+'/Documents/R/y.pdf'); put('Documents/R/other','new'); os.rename(H+'/Documents/R/other',H+'/Documents/R/y.pdf')
r,was=meanwhile(other,lambda:M('Documents/R/y.pdf','Desktop/')); check('another file is there now: nothing is moved',tree()==was and "isn't what it was" in r,r)
r,was=meanwhile(lambda:put('Desktop/y.pdf','already'),lambda:M('Documents/R/y.pdf','Desktop/')); check('something is at the new place now: nothing is replaced',tree()==was and open(H+'/Desktop/y.pdf').read()=='already',r)
# A stop between two moves: the answer says which ones are done.
for i in range(30): put(f'Documents/R/s{i}.txt',f's{i}')
def stop():
    while not os.path.exists(H+'/Downloads/s0.txt'): time.sleep(.0005)
    open(run+'/STOP','w').write('Esc held down')
t=threading.Thread(target=stop); t.start(); r=L(*[(f'Documents/R/s{i}.txt','Downloads/') for i in range(30)]); t.join(); k=sum(os.path.exists(f'{H}/Downloads/s{i}.txt') for i in range(30))
check('a stop in the middle: it says exactly what is done','STOP' in r and 0<k<30 and f'-> Downloads/s{k-1}.txt. Not done: Documents/R/s{k}.txt ->' in r,f'{k} moved: '+r); os.remove(run+'/STOP')
p.stdin.close(); p.wait(5); del env['OFFHAND_LISTENING_FILE']; p=subprocess.Popen(['osascript','-l','JavaScript',REPO+'/lib/mac-mcp.js','--serve','filetest'],stdin=subprocess.PIPE,stdout=subprocess.PIPE,env=env,text=True)
now=tree(); open(run+'/STOP','w').write('x'); r=M('Documents/b.pdf','Desktop/'); check('stop',tree()==now and 'STOP' in r,r)
p.stdin.close(); p.wait(5); os.remove(run+'/STOP')
env['OFFHAND_DRY_RUN']='1'; p=subprocess.Popen(['osascript','-l','JavaScript',REPO+'/lib/mac-mcp.js','--serve','filetest'],stdin=subprocess.PIPE,stdout=subprocess.PIPE,env=env,text=True)
r=call('move_files',new_folder='Documents/Dry',moves=[{'from':'Documents/b.pdf','to':'Documents/Dry/'}]); check('dry run moves nothing',tree()==now and not os.path.exists(H+'/Documents/Dry') and r.startswith('Done'),r)
r=call('open_file',path='Documents/b.pdf'); check('a document may be opened (dry run)',r.startswith('Done'),r)
p.stdin.close(); p.wait(5); shutil.rmtree(S); sys.exit(print(ok,'passed',bad,'failed') or bad>0)
