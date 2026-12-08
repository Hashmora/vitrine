#!/usr/bin/env python3
"""Automated SG_DRIVER smoke capture: playlist Sort, pull/find, queue Edit/Close."""
import argparse
import datetime as dt
import json
from pathlib import Path
import signal
import subprocess
import time
import urllib.parse
import urllib.request
import zipfile

LIST = 'SPTFreeTierPlaylistTableView'
DOCK = 'Vitrine.LocalSearchDock'
CLOSE = 'Vitrine.LocalSearchClose'
SORT = 'Vitrine.PlaylistSort'
HOST = 'Vitrine.SharedNavigationHeader'
EDIT = 'queue-edit-button'
EDIT_CLOSE = 'queue-close-edit-button'


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--udid', default='ED66415E-FC8E-44EA-B306-33BB985B9CE8')
    p.add_argument('--port', type=int, default=8087)
    p.add_argument('--playlist-uri', help='Optional Spotify playlist URI to open automatically; otherwise use the current playlist.')
    p.add_argument('--section', choices=('all', 'playlist', 'queue'), default='all')
    p.add_argument('--no-video', action='store_true')
    p.add_argument('--output', type=Path, default=Path.home() / 'Downloads')
    a = p.parse_args()
    root = a.output / ('vitrine-playlist-auto-' + dt.datetime.now().strftime('%Y%m%d-%H%M%S-%f'))
    root.mkdir(parents=True)
    marks = []
    started = time.monotonic()
    def stamp(): return round(time.monotonic() - started, 5)
    def save(path, data): path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + '\n')
    def sim(*args): return subprocess.run(['xcrun', 'simctl', *args], check=True, capture_output=True, text=True, timeout=20)
    def req(cmd, **params):
        url = f'http://127.0.0.1:{a.port}/{cmd}?' + urllib.parse.urlencode(params)
        with urllib.request.urlopen(urllib.request.Request(url, headers={'X-Phone-Driver':'1'}), timeout=12) as r:
            raw = r.read().decode('utf-8', 'replace')
        return raw if cmd == 'tree' else json.loads(raw)
    def action(cmd, **params):
        t = stamp()
        result = req(cmd, **params)
        marks.append({'start': t, 'end': stamp(), 'cmd': cmd, 'params': params, 'result': result})
        if not result.get('ok'): raise RuntimeError(f'{cmd}: {result.get("error", result)}')
        return result
    def shown(identifier):
        r = req('find', id=identifier)
        return next((v for v in r.get('views', []) if v.get('shown')), None)
    def wait_id(identifier, seconds=5):
        end = time.monotonic() + seconds
        while time.monotonic() < end:
            v = shown(identifier)
            if v: return v
            time.sleep(.15)
        raise RuntimeError(f'{identifier} not visible after {seconds}s')
    def snap(folder):
        folder.mkdir(parents=True, exist_ok=True)
        save(folder/'state.json', req('state'))
        (folder/'tree.txt').write_text(req('tree'))
        geometry = {}
        ids = (LIST, 'SPTFreeTierPlaylistSearchTableView', '_contentViewContainer', 'PL.Header', SORT,
               HOST, 'Vitrine.PlaylistTrailingGroup', DOCK, CLOSE, 'Vitrine.PlaylistFindPullPreview', EDIT, EDIT_CLOSE)
        for identifier in ids:
            r = req('find', id=identifier); geometry[identifier] = {'find':r}
            for v in r.get('views', [])[:3]:
                paths = ['frame', 'bounds', 'alpha', 'hidden', 'layer.hidden', 'layer.animationKeys', 'layer.presentationLayer.frame']
                if identifier in (LIST, 'SPTFreeTierPlaylistSearchTableView'):
                    paths += ['contentOffset', 'contentInset', 'adjustedContentInset', 'tracking', 'dragging']
                geometry[identifier][str(v['index'])] = {k:req('get', id=identifier, index=v['index'], path=k) for k in paths}
        nav = req('find', **{'class':'ContainerUI_NavigationBarKit.SPNavigationBar'})
        geometry['navigationBar'] = {'find':nav}
        for v in nav.get('views', [])[:3]:
            geometry['navigationBar'][str(v['index'])] = {k:req('get', **{'class':'ContainerUI_NavigationBarKit.SPNavigationBar', 'index':v['index'], 'path':k}) for k in ('alpha','layer.hidden','userInteractionEnabled')}
        save(folder/'geometry.json', geometry)
        sim('io', a.udid, 'screenshot', str(folder/'screen.png'))
    def transition(name, run):
        folder = root/name; folder.mkdir()
        snap(folder/'before')
        video = None; log = None
        try:
            if not a.no_video:
                log = (folder/'video.log').open('w')
                video = subprocess.Popen(['xcrun','simctl','io',a.udid,'recordVideo','--codec=h264',str(folder/'motion.mov')], stdout=log, stderr=subprocess.STDOUT)
                time.sleep(.5)
            run(); time.sleep(.8)
        finally:
            if video:
                if video.poll() is None:
                    video.send_signal(signal.SIGINT)
                    try: video.wait(timeout=10)
                    except subprocess.TimeoutExpired: video.kill(); video.wait()
                log.close()
            save(root/'actions.json', marks)
        snap(folder/'after')
        print(name, 'captured', flush=True)
    def rest():
        view = wait_id(LIST)
        content = shown('_contentViewContainer')
        if not content: raise RuntimeError('No visible playlist header content container; refusing to guess its resting offset')
        target = -content['frame'][3]
        current = view.get('contentOffset', [0,0])[1]
        delta = target - current
        if abs(delta) > 1:
            action('scroll', id=LIST, by=f'0,{delta}', animated=1)
            time.sleep(.7)
    def swipe(dy, duration=.55, hold=0):
        x,y,w,h = wait_id(LIST)['frame']
        sx = round(x+w*.5); sy = round(y+h*.45)
        action('swipe', **{'from':f'{sx},{sy}','to':f'{sx},{sy+dy}', 'duration':duration, 'hold':hold})
    result = 0
    try:
        booted = json.loads(sim('list','devices','booted','-j').stdout)['devices']
        if not any(d.get('udid') == a.udid for ds in booted.values() for d in ds): raise RuntimeError('Specified simulator is not booted')
        initial = req('state')
        if not initial.get('ok'): raise RuntimeError('SG_DRIVER unavailable')
        save(root/'meta.json', {'udid':a.udid,'port':a.port,'initial':initial, 'playlist_uri':a.playlist_uri, 'mode':'automatic; actions use SG_DRIVER; no manual gestures'})
        if a.section in ('all','playlist'):
            if a.playlist_uri:
                if not a.playlist_uri.startswith('spotify:playlist:'): raise RuntimeError('Expected spotify:playlist:… URI')
                sim('openurl', a.udid, a.playlist_uri)
            wait_id(LIST, 15); rest()
            transition('01_sort_collapse', lambda: swipe(-220))
            transition('02_sort_expand', rest)
            # Short drag followed by release; the driver's swipe has no multi-point reversal.
            transition('03_pull_short', lambda: swipe(18, .35))
            rest()
            transition('04_pull_open', lambda: swipe(95, .75, .5))
            wait_id(DOCK, 6)
            transition('05_focus_close', lambda: action('tap', id=CLOSE))
            wait_id(LIST, 6); snap(root/'06_playlist_after_close')
        if a.section in ('all','queue'):
            if not shown(EDIT) and not shown(EDIT_CLOSE):
                action('player.open'); wait_id('QueueButtonNowPlaying', 6)
                action('tap', id='QueueButtonNowPlaying'); wait_id(EDIT, 6)
            if shown(EDIT_CLOSE): action('tap', id=EDIT_CLOSE); wait_id(EDIT)
            transition('07_queue_edit', lambda: action('tap', id=EDIT))
            wait_id(EDIT_CLOSE)
            transition('08_queue_close', lambda: action('tap', id=EDIT_CLOSE))
            wait_id(EDIT)
    except Exception as exc:
        result = 1; save(root/'error.json', {'error':str(exc)}); print('Stopped:', exc, flush=True)
    finally:
        save(root/'actions.json', marks)
        archive = root.with_suffix('.zip')
        with zipfile.ZipFile(archive, 'w', compression=zipfile.ZIP_DEFLATED) as z:
            for f in sorted(root.rglob('*')):
                if f.is_file(): z.write(f, f.relative_to(root))
        print('ARCHIVE:', archive, flush=True)
    return result

if __name__ == '__main__': raise SystemExit(main())
