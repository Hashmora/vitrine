#!/usr/bin/env python3
"""Read-only navigation bar snapshots and a separate uninstrumented video of Music."""
import argparse, datetime, json, os, plistlib, re, shutil, subprocess, sys, tempfile, time

from pathlib import Path

BUNDLE = "com.apple.Music"

EXPECTED_BUILD = "4025.400.9"

WINDOWS = r"""
NSMutableArray *wins = [NSMutableArray array];
for (UIScene *scene in [[UIApplication sharedApplication] connectedScenes]) {
    if ([scene isKindOfClass:[UIWindowScene class]]) {
        [wins addObjectsFromArray:[(UIWindowScene *)scene windows]];
    }
}
if ([wins count] == 0) [wins addObjectsFromArray:[[UIApplication sharedApplication] windows]];
"""

def expr(body):
    # Avoid collisions with debug symbols in the app and loaded libraries.
    names = "wins scene out q w i item v d r t safe g sub seen key name s obj tab p sig inv value pair l k a f b c child".split()
    mapping = {name: "amprobe26_" + name for name in names}
    pattern = re.compile(r""" "(?:\\.|[^"\\])*" | '(?:\\.|[^'\\])*' | (?<![.\w])(?: """ + "|".join(names) + r""")\b """, re.VERBOSE)
    body = pattern.sub(lambda m: mapping.get(m.group(), m.group()), body)
    return "expression -l objc -O -- ({ " + " ".join(body.splitlines()) + " })"

VIEWS = expr(WINDOWS + r"""
NSMutableString *out=[NSMutableString string];
NSMutableArray *q=[NSMutableArray arrayWithArray:wins];
NSUInteger i=0;
while(i<[q count] && i<3000){
    UIView *v=[q objectAtIndex:i++];
    [out appendFormat:@"V ptr=%p parent=%p layer=%p class=%@ alpha=%.4f hidden=%d clips=%d\n",v,v.superview,v.layer,NSStringFromClass([v class]),(double)v.alpha,v.hidden,v.clipsToBounds];
    for(UIGestureRecognizer *g in v.gestureRecognizers)
        [out appendFormat:@" G view=%p class=%@ state=%ld enabled=%d\n",v,NSStringFromClass([g class]),(long)g.state,g.enabled];
    [q addObjectsFromArray:v.subviews];
}
[out appendFormat:@"VIEW_COUNT=%lu\n",(unsigned long)i];
(id)out;
""")

CONTROLLERS = expr(WINDOWS + r"""
NSMutableString *out=[NSMutableString string]; NSMutableArray *q=[NSMutableArray array]; NSMutableSet *seen=[NSMutableSet set];
for(UIWindow *w in wins) if(w.rootViewController) [q addObject:w.rootViewController];
for(NSUInteger i=0;i<[q count] && i<500;i++){
    UIViewController *v=[q objectAtIndex:i];
    NSValue *key=[NSValue valueWithPointer:(const void *)v];
    if([seen containsObject:key]) continue; [seen addObject:key];
    [out appendFormat:@"VC %p %@ parent=%p presented=%p loaded=%d\n",v,NSStringFromClass([v class]),v.parentViewController,v.presentedViewController,v.isViewLoaded];
    if([v isKindOfClass:[UITabBarController class]]) {
        UITabBarController *t=(UITabBarController *)v;
        [out appendFormat:@" TAB controller=%p tabBar=%p selectedVC=%p selectedIndex=%lu\n",t,t.tabBar,t.selectedViewController,(unsigned long)t.selectedIndex];
        for(NSString *name in @[@"bottomAccessory",@"tabs",@"selectedTab"]) {
            SEL s=NSSelectorFromString(name);
            if([t respondsToSelector:s]) {
                id obj=[t performSelector:s];
                [out appendFormat:@" TAB getter=%@ ptr=%p class=%@\n",name,obj,obj?NSStringFromClass([(NSObject *)obj class]):@"nil"];
                if([(NSObject *)obj isKindOfClass:[NSArray class]]) {
                    for(id tab in (NSArray *)obj){
                        [out appendFormat:@"  TAB_ITEM ptr=%p class=%@\n",tab,NSStringFromClass([(NSObject *)tab class])];
                        SEL p=NSSelectorFromString(@"placement");
                        NSMethodSignature *sig=[tab methodSignatureForSelector:p];
                        if(sig && sig.methodReturnLength==sizeof(NSInteger)){
                            NSInvocation *inv=[NSInvocation invocationWithMethodSignature:sig]; inv.target=tab; inv.selector=p; [inv invoke]; NSInteger value=0; [inv getReturnValue:&value];
                            [out appendFormat:@"  placement=%ld\n",(long)value];
                        }
                    }
                }
            }
        }
        SEL s=NSSelectorFromString(@"tabBarMinimizeBehavior");
        NSMethodSignature *sig=[t methodSignatureForSelector:s];
        if(sig && sig.methodReturnLength==sizeof(NSInteger)){
            NSInvocation *inv=[NSInvocation invocationWithMethodSignature:sig]; inv.target=t; inv.selector=s; [inv invoke]; NSInteger value=0; [inv getReturnValue:&value];
            [out appendFormat:@" TAB minimizeBehavior=%ld\n",(long)value];
        }
    }
    [q addObjectsFromArray:v.childViewControllers];
    if(v.presentedViewController) [q addObject:v.presentedViewController];
}
(id)out;
""")

FALLBACK_VIEWS = expr(WINDOWS + r"""
NSMutableString *out = [NSMutableString string];
for (UIWindow *w in wins) {
    SEL s = NSSelectorFromString(@"recursiveDescription");
    if ([w respondsToSelector:s]) {
        [out appendFormat:@"AM_FALLBACK_VIEW_WINDOW %p\n%@\n", w, (id)[w performSelector:s]];
    }
}
(id)out;
""")

FALLBACK_CONTROLLERS = expr(WINDOWS + r"""
NSMutableString *out = [NSMutableString string];
for (UIWindow *w in wins) {
    UIViewController *v = w.rootViewController;
    SEL s = NSSelectorFromString(@"_printHierarchy");
    if (v && [v respondsToSelector:s]) {
        [out appendFormat:@"AM_FALLBACK_VC_WINDOW %p\n%@\n", w, (id)[v performSelector:s]];
    }
}
(id)out;
""")

def run(args, timeout=30, check=True):
    p=subprocess.run(args, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace", timeout=timeout)
    if check and p.returncode:
        raise RuntimeError(f"{' '.join(args)}\n{p.stdout}")
    return p

def choose_device(requested):
    raw=json.loads(run(["xcrun","simctl","list","devices","booted","-j"]).stdout)
    choices=[(d["udid"],d["name"],r) for r,ds in raw["devices"].items() for d in ds if d.get("state")=="Booted"]
    if requested:
        choices=[d for d in choices if d[0].lower()==requested.lower()]
    if len(choices)!=1:
        print("Booted simulators:")
        for d in choices: print("  ",*d)
        raise SystemExit("Boot exactly one simulator or supply --udid UUID.")
    return choices[0]

import signal

PHASES = [
    ('01_library', 'Библиотека, до входа в плейлист'),
    ('02_playlist', 'Открой плейлист, оставь верхние кнопки видимыми'),
    ('03_playlist_scrolled', 'Прокрути плейлист вниз, дождись окончания анимации'),
    ('04_playlist_top', 'Вернись к началу того же плейлиста'),
    ('05_album', 'Открой альбом из этого плейлиста, если доступно'),
    ('06_artist', 'Открой исполнителя из альбома, если доступно'),
    ('07_back_album', 'Вернись в альбом'),
    ('08_back_playlist', 'Вернись в тот же плейлист'),
    ('09_back_library', 'Вернись в библиотеку'),
    ('10_liked_songs', 'Открой избранные треки, если доступны'),
    ('11_liked_scrolled', 'Прокрути избранные треки вниз'),
]
HEADER = re.compile(r'NavigationBar|NavigationButtonBar|UIButtonBar|NavigationItem|BarButton|Platter', re.I)
VIEW_LINE = re.compile(r'^\s*V ptr=(\S+) parent=(\S+) layer=(\S+) class=(\S+) alpha=(\S+) hidden=(\d+)')


def snapshot(udid, pid, path, timeout):
    path.mkdir(parents=True, exist_ok=True)
    shot = run(['xcrun','simctl','io',udid,'screenshot',str(path/'screen.png')], check=False)
    (path/'screenshot.log').write_text(shot.stdout)
    commands = [
        'settings set auto-confirm true',
        'settings set target.max-string-summary-length 2000000',
        'thread list',
        "script p=lldb.debugger.GetSelectedTarget().GetProcess(); ts=[t for t in p if t.GetQueueName() == 'com.apple.main-thread' or t.GetName() == 'com.apple.main-thread']; p.SetSelectedThread(ts[0]) if ts else p.SetSelectedThread(p.GetThreadAtIndex(0))",
        'expression -l objc -- @import UIKit;',
        'expression -l objc -- @import QuartzCore;',
        'script print("=== FALLBACK VIEWS ===")', FALLBACK_VIEWS,
        'script print("=== FALLBACK CONTROLLERS ===")', FALLBACK_CONTROLLERS,
        'script print("=== CONTROLLERS ===")', CONTROLLERS,
        'script print("=== VIEWS ===")', VIEWS,
        'process detach',
    ]
    cmd = path/'commands.lldb'
    cmd.write_text('\n'.join(commands)+'\n')
    try:
        result = run(['xcrun','lldb','--batch','-p',str(pid),'-o',f'command source -e false "{cmd}"'], timeout=timeout, check=False)
        content, rc = result.stdout, result.returncode
    except subprocess.TimeoutExpired as exc:
        content = exc.stdout or ''
        if isinstance(content, bytes): content = content.decode(errors='replace')
        content += '\nLLDB timeout: check that Music resumed before proceeding.\n'
        rc = -1
    (path/'runtime.log').write_text(content)
    # Header identities from the actual runtime output, not LLDB's echoed expressions.
    objects = []
    for line in content.splitlines():
        m = VIEW_LINE.match(line)
        if m and HEADER.search(m[4]):
            objects.append(dict(zip(('address','parent','layer','class','alpha','hidden'), m.groups())))
    (path/'header-objects.json').write_text(json.dumps(objects,indent=2))
    status = {'returncode':rc,'header_objects':len(objects),'screenshot':shot.returncode==0,
              'views':bool(re.search(r'(?m)^\s*VIEW_COUNT=[1-9]\d*',content)),
              'errors':[line[:500] for line in content.splitlines() if line.startswith('error:')][:20]}
    (path/'status.json').write_text(json.dumps(status,indent=2))
    print(status)
    return status, objects


def record(udid, output):
    print('Запись без LLDB: Library → Playlist → Album → Artist → Back; затем медленный свайп назад с отменой и повторный Back. Между действиями оставляй паузу.')
    with (output/'video.log').open('w') as log:
        proc = subprocess.Popen(['xcrun','simctl','io',udid,'recordVideo','--codec=h264',str(output/'navigation.mov')], stdout=log, stderr=subprocess.STDOUT, start_new_session=True)
        try:
            input('Запись запущена. Enter в терминале = завершить запись: ')
        except (KeyboardInterrupt, EOFError):
            pass
        finally:
            if proc.poll() is None:
                proc.send_signal(signal.SIGINT)
                try: proc.wait(timeout=20)
                except subprocess.TimeoutExpired:
                    proc.terminate(); proc.wait(timeout=5)


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--udid',default='34713D08-5043-412D-9342-7F6E4F0D891D')
    ap.add_argument('--pid',type=int)
    ap.add_argument('--timeout',type=int,default=120)
    ap.add_argument('--out',type=Path,default=Path.home()/'Downloads')
    ap.add_argument('--no-video',action='store_true')
    ap.add_argument('--video-only',action='store_true')
    args = ap.parse_args()
    if sys.platform != 'darwin': raise SystemExit('Run on macOS with Xcode.')
    if args.no_video and args.video_only: ap.error('Choose either --no-video or --video-only.')
    udid,name,runtime = choose_device(args.udid)
    app = Path(run(['xcrun','simctl','get_app_container',udid,BUNDLE,'app']).stdout.strip())
    with (app/'Info.plist').open('rb') as f: info = plistlib.load(f)
    if info.get('CFBundleVersion') != EXPECTED_BUILD or info.get('DTPlatformName') != 'iphonesimulator':
        raise SystemExit('Unexpected Music build or platform; no attach performed.')
    pid = args.pid
    if pid is None:
        launch = run(['xcrun','simctl','launch',udid,BUNDLE]).stdout
        m = re.search(r'com\.apple\.Music:\s*(\d+)',launch)
        if not m: raise SystemExit('Music PID not found: '+launch)
        pid = int(m[1])
    output = args.out.expanduser().resolve()/('music-header-probe-'+datetime.datetime.now().strftime('%Y%m%d-%H%M%S-%f'))
    output.mkdir(parents=True)
    (output/'metadata.json').write_text(json.dumps({'udid':udid,'name':name,'runtime':runtime,'pid':pid,'build':info.get('CFBundleVersion'),'app':str(app)},indent=2))
    print('PID:',pid,'Output:',output,'\nUse a test library: the archive includes screenshots and view descriptions.')
    statuses, identities = {}, {}
    if not args.video_only:
        for label, description in PHASES:
            try: answer = input(f'\n{label}: {description}\nEnter = capture, s = skip, q = finish snapshots: ').strip().lower()
            except (EOFError,KeyboardInterrupt): break
            if answer == 'q': break
            if answer == 's': continue
            status, objects = snapshot(udid,pid,output/label,args.timeout)
            statuses[label] = status
            for obj in objects:
                key = obj['class']+' '+obj['address']
                identities.setdefault(key,[]).append({'phase':label,'parent':obj['parent'],'layer':obj['layer'],'alpha':obj['alpha'],'hidden':obj['hidden']})
            if not status['views'] or status['returncode'] != 0:
                print('Incomplete capture. Verify Music is responsive before further snapshots.')
                break
    (output/'summary.json').write_text(json.dumps(statuses,indent=2))
    (output/'identity.json').write_text(json.dumps(identities,indent=2))
    if not args.no_video:
        try:
            if input('\nВернись в Library. Enter = record video, s = skip: ').strip().lower() != 's': record(udid,output)
        except (EOFError,KeyboardInterrupt): pass
    archive = shutil.make_archive(str(output),'zip',root_dir=output.parent,base_dir=output.name)
    print('\nARCHIVE:',archive)
    return 0

if __name__ == '__main__':
    sys.exit(main())
