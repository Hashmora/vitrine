#!/usr/bin/env python3
"""Automated SG_DRIVER smoke capture: playlist Sort, pull/find, queue Edit/Close."""
import argparse
import datetime as dt
import json
import re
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
CLEAR = 'Vitrine.LocalSearchClear'
LOCAL_BACK = 'Vitrine.LocalSearchBack'
LOCAL_TEXT = 'Vitrine.LocalSearchTextField'
PREVIEW = 'Vitrine.PlaylistFindPullPreview'
BLUR = 'Vitrine.PlaylistFindPullBlur'
SORT = 'Vitrine.PlaylistSort'
HOST = 'Vitrine.SharedNavigationHeader'
DROPDOWN = 'Vitrine.Dropdown.Panel'
DURATION = 'now-playing-bar-duration'
EDIT = 'queue-edit-button'
EDIT_CLOSE = 'queue-close-edit-button'


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--udid', default='ED66415E-FC8E-44EA-B306-33BB985B9CE8')
    p.add_argument('--port', type=int, default=8087)
    p.add_argument('--playlist-uri', help='Optional Spotify playlist URI to open automatically; otherwise use the current playlist.')
    p.add_argument('--section', choices=('all', 'playlist', 'queue', 'sort', 'library-create', 'sort-more', 'main-search', 'dj-preview'), default='all')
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
    def wait_gone(identifier, seconds=5):
        deadline = time.monotonic() + seconds
        while time.monotonic() < deadline:
            if not shown(identifier): return
            time.sleep(.12)
        raise RuntimeError(f'{identifier} remains visible')
    def snap(folder):
        folder.mkdir(parents=True, exist_ok=True)
        save(folder/'state.json', req('state'))
        (folder/'tree.txt').write_text(req('tree'))
        geometry = {}
        ids = (LIST, 'SPTFreeTierPlaylistSearchTableView', '_contentViewContainer', 'PL.Header', SORT,
               HOST, 'Vitrine.PlaylistTrailingGroup', DOCK, CLOSE, CLEAR, LOCAL_BACK, LOCAL_TEXT, PREVIEW, BLUR, EDIT, EDIT_CLOSE,
               DROPDOWN, 'Vitrine.Dropdown.DeferredStatus', 'Vitrine.PlaylistMenu.Sort', 'YourLibraryHeader.plus', DURATION, 'Components.UI.ProgressBarUnitNowPlaying', 'SPTNowPlayingSliderV2',
               '_backgroundViewContainer', 'Components.Header.UI.ArtworkImage',
               'Vitrine.LegacyBrowseSearchPill', 'Vitrine.LegacySearchInputDock',
               'Vitrine.LegacySearchClose', 'Vitrine.LegacySearchMagnifier',
               'SearchBarSearch.TextField', 'SearchBarSearch.Placeholder', 'SearchBarSearch.Suffix',
               'Vitrine.LegacySearchFieldBacking', 'Vitrine.LocalSearchPill', 'Vitrine.LegacyTabBarHost',
               'Components.UI.SideDrawerButton', 'SearchToolBar.AccessoryItem.ScannablesButton',
               'Vitrine.SearchToolbarGlass', 'Vitrine.PlaylistSort.Option')
        for identifier in ids:
            r = req('find', id=identifier); geometry[identifier] = {'find':r}
            for v in r.get('views', [])[:3]:
                paths = ['frame', 'bounds', 'alpha', 'hidden', 'layer.hidden', 'layer.animationKeys', 'layer.presentationLayer.frame']
                if identifier in ('SearchBarSearch.TextField', 'SearchBarSearch.Placeholder', 'SearchBarSearch.Suffix'):
                    paths += ['textContainerInset', 'textContainer.lineFragmentPadding']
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
    def rect(identifier, path):
        view = wait_id(identifier)
        value = req('get', id=identifier, index=view['index'], path=path)
        nums = re.findall(r'[-+]?\d+(?:\.\d+)?(?:[eE][-+]?\d+)?', str(value.get('value', '')))
        if not value.get('ok') or len(nums) != 4:
            raise RuntimeError(f'Cannot read {identifier}.{path}: {value}')
        return tuple(map(float, nums))
    def leading_circle():
        circles = req('find', **{'class': 'SGRLegacyCircle'}).get('views', [])
        live = [v for v in circles if v.get('shown') and v['frame'][2] >= 30]
        if not live: raise RuntimeError('No visible leading tab circle')
        return min(live, key=lambda v: v['frame'][0])
    def parked_geometry(pill, close_id):
        lead = leading_circle()['frame']
        host = wait_id('Vitrine.LegacyTabBarHost')['frame']
        frame = wait_id(pill)['frame']
        close = wait_id(close_id)['frame']
        expected_close = [host[0]+host[2]-20-lead[3], lead[1], lead[3], lead[3]]
        expected = [lead[0]+lead[2]+8, lead[1], expected_close[0]-8-(lead[0]+lead[2]+8), lead[3]]
        if any(abs(x-y)>3 for x,y in zip(close,expected_close)):
            raise RuntimeError(f'Parked close is outside trailing slot: {close}; expected {expected_close}')
        if any(abs(x-y)>3 for x,y in zip(frame,expected)):
            raise RuntimeError(f'Parked search is outside composed slot: {frame}; expected {expected}')
        return {'pill':frame, 'expected':expected, 'lead':lead, 'host':host, 'close':close, 'expectedClose':expected_close}
    def rest_target():
        # The content height is *collapsed* when scrolled. The full outer
        # height minus the local reserved chrome is the invariant native rest.
        full = rect('PL.Header', 'bounds')[3]
        reserved = rect('_contentViewContainer', 'frame')[1]
        inset = rect(LIST, 'adjustedContentInset')[0]
        if not (0 <= reserved < full and reserved <= 200 and abs(full-inset) <= 2):
            raise RuntimeError(f'Unexpected header geometry: full={full}, reserved={reserved}, inset={inset}')
        return reserved-full
    def assert_top(target, seconds=4):
        # Spotify can settle anywhere in the expanded header's native top
        # interval. Do not demand a second programmatic scroll to its initial
        # offset; that would mask the regression this test checks.
        deadline = time.monotonic() + seconds
        lower = -rect(LIST, 'adjustedContentInset')[0]
        while time.monotonic() < deadline:
            actual = wait_id(LIST).get('contentOffset', [0,0])[1]
            if lower - 2 <= actual <= target + 2 and shown(SORT):
                return actual
            time.sleep(.15)
        raise RuntimeError(f'Playlist did not return to top with Sort: range={lower:.2f}..{target:.2f}, actual={actual:.2f}')
    def rest():
        target = rest_target()
        current = wait_id(LIST).get('contentOffset', [0,0])[1]
        delta = target - current
        if current > target + 2:
            action('scroll', id=LIST, by=f'0,{delta}', animated=1)
            time.sleep(.6)
        assert_top(target)
        if shown(DOCK): raise RuntimeError('Unexpected focus on ordinary return to top')
        return target
    def swipe(dy, duration=.55, hold=0, reverse=False, probe=False):
        x,y,w,h = wait_id(LIST)['frame']
        # Start on the scrolling list, clear of the player at the bottom.
        sx = round(x+w*.5); sy = round(y+h*.65)
        params = {'from':f'{sx},{sy}', 'to':f'{sx},{sy+dy}', 'duration':duration, 'hold':hold}
        if reverse:
            params.update(returnTo=f'{sx},{sy+12}', returnDuration=.55)
        if probe:
            params['probeIDs'] = ','.join((PREVIEW, BLUR, DOCK, CLOSE))
        return action('swipe', **params)
    def held_without_focus(result, full):
        held = result.get('held')
        if not held: raise RuntimeError('No held-touch sample; rebuild the updated SG_DRIVER')
        views = held['views']
        if views.get(DOCK) or views.get(CLOSE) or held.get('responderID') == 'PL.SearchViewController.SearchBar':
            raise RuntimeError('Search focused before finger release')
        if full:
            frames = views.get(PREVIEW, [])
            if not frames or not views.get(BLUR): raise RuntimeError('Full pull has no visible preview/blur')
            width = max(r[2] for r in frames)
            screen_width = max(r[2] for r in views[BLUR])
            if width < screen_width - 25:
                raise RuntimeError(f'Preview is not full-width while held: {width:.1f}')
        elif views.get(PREVIEW) or views.get(BLUR):
            raise RuntimeError('Native lead-in unexpectedly started search')
    def verify_short(target):
        time.sleep(.55)
        if shown(DOCK): raise RuntimeError('Short pull incorrectly triggered focus')
        if shown('Vitrine.PlaylistFindPullPreview') or shown('Vitrine.PlaylistFindPullBlur'):
            raise RuntimeError('Short pull left a preview/backdrop on screen')
        assert_top(target)
    def verify_close(target):
        wait_id(LIST, 6)
        assert_top(target)
        if shown(DOCK): raise RuntimeError('Dock remained after close')
        if shown('Vitrine.PlaylistFindPullBlur'): raise RuntimeError('Pull backdrop remained after close')
    result = 0
    try:
        booted = json.loads(sim('list','devices','booted','-j').stdout)['devices']
        if not any(d.get('udid') == a.udid for ds in booted.values() for d in ds): raise RuntimeError('Specified simulator is not booted')
        initial = req('state')
        if not initial.get('ok'): raise RuntimeError('SG_DRIVER unavailable')
        save(root/'meta.json', {'udid':a.udid,'port':a.port,'initial':initial, 'playlist_uri':a.playlist_uri, 'mode':'automatic; actions use SG_DRIVER; no manual gestures'})
        menu_attempts = []
        def open_timed_menu(identifier, name):
            button = wait_id(identifier)
            before = req('log')
            t = time.monotonic()
            action('tap', id=identifier, index=button['index'])
            panel_time = None
            record = {'attempt': len(menu_attempts)+1, 'identifier': identifier,
                      'observedPanelSeconds': None, 'loadingObserved': False, 'ready': False}
            menu_attempts.append(record)
            try:
                deadline = t+8
                while time.monotonic() < deadline:
                    if shown('Vitrine.Dropdown.DeferredStatus'):
                        record['loadingObserved'] = True
                        raise RuntimeError('Special dropdown displayed a loading row')
                    panel = shown(DROPDOWN)
                    if panel and panel_time is None:
                        panel_time = time.monotonic()-t
                        record['observedPanelSeconds'] = panel_time
                    current = req('log', since=before.get('last', 0))
                    record['driverLog'] = current
                    if panel and name in json.dumps(current, ensure_ascii=False):
                        record['observedReadySeconds'] = time.monotonic()-t
                        record['ready'] = True
                        return
                    time.sleep(.1)
                raise RuntimeError('Owned dropdown did not load live rows')
            finally:
                save(root/'menu-timings.json', {'attempts': menu_attempts})
        def dismiss_timed_menu():
            x,y,w,h = wait_id(DROPDOWN)['frame']
            # The panel is 250pt wide; choose an outside point, without
            # firing any of the real options or changing the sort order.
            outside_x = x-8 if x >= 16 else x+w+8
            action('tap', at=f'{round(outside_x)},{round(y+h*.5)}')
            deadline = time.monotonic()+5
            while time.monotonic() < deadline:
                if not shown(DROPDOWN):
                    time.sleep(.6)
                    return
                time.sleep(.12)
            raise RuntimeError('Owned dropdown did not dismiss')
        def exercise_menu(identifier, name):
            open_timed_menu(identifier, name)
            dismiss_timed_menu()
            open_timed_menu(identifier, name)
        if a.section == 'library-create':
            transition('library_create_owned_dropdown', lambda: exercise_menu('YourLibraryHeader.plus', 'Library Create read '))
        if a.section == 'sort':
            if a.playlist_uri:
                if not a.playlist_uri.startswith('spotify:playlist:'): raise RuntimeError('Expected spotify:playlist:… URI')
                sim('openurl', a.udid, a.playlist_uri)
            wait_id(LIST, 15); rest()
            transition('sort_owned_dropdown', lambda: exercise_menu(SORT, 'playlist sort read '))
            # The last menu remains visible for the capture. No option is picked.
        if a.section == 'dj-preview':
            # Start on the DJ Now Playing screen; all subsequent actions
            # are driver touches. Do not select or change the DJ voice.
            picker = 'Vitrine.Dropdown.DJPicker'
            def panel_identities():
                panels = [v for v in req('find', id=DROPDOWN).get('views', []) if v.get('shown')]
                addresses = set()
                for panel in panels:
                    desc = req('get', id=DROPDOWN, index=panel['index'], path='description').get('value', '')
                    address = re.search(r'0x[0-9a-fA-F]+', str(desc))
                    if not address: raise RuntimeError(f'No panel identity in {desc}')
                    addresses.add(address.group(0))
                return addresses
            def open_dj_picker():
                if not shown(DROPDOWN): action('tap', id='Context menu')
                wait_id('Vitrine.Dropdown.More', 10)
                if shown(picker): raise RuntimeError('DJ picker incorrectly promoted to root')
                root_panels = panel_identities()
                action('tap', id='Vitrine.Dropdown.More')
                wait_id(picker, 10)
                time.sleep(.5)
                before = panel_identities()
                if len(before-root_panels) != 1: raise RuntimeError(f'More panel not found: {before}')
                start_log = req('log').get('last', 0)
                action('tap', id=picker)
                deadline = time.monotonic()+10
                while time.monotonic() < deadline:
                    logs = req('log', since=start_log)
                    if 'DJ voice picker morphed from More panel' in json.dumps(logs): break
                    time.sleep(.12)
                else: raise RuntimeError('The DJ picker did not take the hosted transition')
                time.sleep(.5)
                after = panel_identities()
                if before != after: raise RuntimeError(f'DJ picker replaced the More stack: {before} -> {after}')
                save(root/'dj-hosted-transition.json', {'before':sorted(before),'after':sorted(after),'log':logs})
            transition('dj_more_to_voice_picker', open_dj_picker)
        if a.section == 'main-search':
            browse = 'Vitrine.LegacyBrowseSearchPill'
            dock = 'Vitrine.LegacySearchInputDock'
            close = 'Vitrine.LegacySearchClose'
            glyph = 'Vitrine.LegacySearchMagnifier'
            text_id = 'SearchBarSearch.TextField'
            if shown(dock):
                if not shown(close): action('tap', id=text_id); wait_id(close)
                action('tap', id=close); wait_gone(dock)
            if not shown(browse): action('tap', id='TabBar.Item.Search')
            start = wait_id(browse)['frame']
            samples = []
            def text_value(identifier):
                v = wait_id(identifier)
                return req('get', id=identifier, index=v['index'], path='text').get('value')
            def check_text_slot(stage):
                mark = wait_id(glyph)['frame']
                parts = []
                for identifier in (text_id, 'SearchBarSearch.Placeholder', 'SearchBarSearch.Suffix'):
                    text = shown(identifier)
                    if not text: continue
                    inset = rect(identifier, 'textContainerInset')
                    padding = req('get', id=identifier, index=text['index'], path='textContainer.lineFragmentPadding')
                    x = text['frame'][0]+inset[1]+float(padding['value'])
                    parts.append({'id':identifier, 'frame':text['frame'], 'textStartX':x})
                    if x < mark[0]+mark[2]+2:
                        raise RuntimeError(f'{identifier} overlaps magnifier ({stage})')
                # Also inspect the actual TextKit cursor/fragment, not just
                # the declared UITextView frame and its model insets.
                rendered = []
                native = shown(text_id)
                if native:
                    lines = req('tree').splitlines()
                    frame_re = re.compile(r'\{\{([-+\d.eE]+),\s*([-+\d.eE]+)\},\s*\{([-+\d.eE]+),\s*([-+\d.eE]+)\}\}')
                    for i, line in enumerate(lines):
                        if 'id=SearchBarSearch.TextField' not in line or ' hidden ' in line: continue
                        depth = len(line)-len(line.lstrip())
                        stack = [(depth, native['frame'][0])]
                        for child in lines[i+1:]:
                            level = len(child)-len(child.lstrip())
                            if level <= depth: break
                            while stack and stack[-1][0] >= level: stack.pop()
                            frame = frame_re.search(child)
                            if not frame or not stack: continue
                            origin = stack[-1][1]+float(frame.group(1))
                            stack.append((level, origin))
                            if ' hidden' in child: continue
                            kind = child.strip().split()[0]
                            if kind in ('UIStandardTextCursorView', '_UITextLayoutFragmentView') and float(frame.group(3))>0:
                                rendered.append({'kind':kind,'x':origin})
                                if origin < mark[0]+mark[2]+1:
                                    raise RuntimeError(f'Rendered {kind} overlaps magnifier ({stage}): {origin}')
                        break
                samples.append({'stage':stage, 'browse':start,'dock':wait_id(dock)['frame'], 'glyph':mark,
                                'parts':parts, 'rendered':rendered, 'query':text_value(text_id)})
                save(root/'main-search-geometry.json', samples)
            def focus_main():
                action('tap', id=browse)
                wait_id(dock); wait_id(close); time.sleep(.55)
                if start[1]-wait_id(dock)['frame'][1] < 40:
                    raise RuntimeError('No software keyboard lift; enable software keyboard with scripts/sim-keyboard.sh')
                check_text_slot('focused')
                action('type', text='jazz')
                time.sleep(.45)
                check_text_slot('typed')
                # Use coordinates, not accessibility activation: exercise the
                # dock's hit testing and verify that the input really changes.
                clear = wait_id('Vitrine.LegacySearchClear')['frame']
                action('tap', at=f'{round(clear[0]+clear[2]/2)},{round(clear[1]+clear[3]/2)}')
                time.sleep(.35)
                if text_value(text_id): raise RuntimeError('Focused clear tap did not reach the native input')
                action('type', text='jazz'); time.sleep(.35)
                check_text_slot('typed_again')
            transition('main_search_focus', focus_main)
            query = text_value(text_id)
            if not query: raise RuntimeError('No test query entered')
            def check_parked():
                wait_id(close); wait_id(dock); time.sleep(.4)
                pill = 'Vitrine.LegacySearchFieldBacking' if shown('Vitrine.LegacySearchFieldBacking') else browse
                restored = parked_geometry(pill, close)['pill']
                if any(abs(start[i]-restored[i])>3 for i in (0,1,3)) or abs(start[2]-restored[2]-restored[3]-8)>3:
                    raise RuntimeError(f'Field did not return to its initial row with close reserved: {start} -> {restored}')
                if text_value(text_id) != query: raise RuntimeError('Keyboard dismissal changed the query')
                check_text_slot('parked')
            def hide_keyboard():
                action('keyboard.dismiss')
                check_parked()
            transition('main_search_keyboard_hide', hide_keyboard)
            def switch_tab():
                lead = leading_circle()['frame']
                action('tap', at=f'{round(lead[0]+lead[2]/2)},{round(lead[1]+lead[3]/2)}')
                wait_gone(dock)
                time.sleep(.5)
                circles = req('find', **{'class':'SGRLegacyCircle', 'label':'Search'}).get('views', [])
                target = next((v for v in circles if v.get('shown')), None)
                if target:
                    frame = target['frame']
                    action('tap', at=f'{round(frame[0]+frame[2]/2)},{round(frame[1]+frame[3]/2)}')
                else:
                    labels = req('find', **{'class':'UITabBarButtonLabel', 'text':'Search'}).get('views', [])
                    target = next((v for v in labels if v.get('shown')), None)
                    if target:
                        frame = target['frame']
                        action('tap', at=f'{round(frame[0]+frame[2]/2)},{round(frame[1]+frame[3]/2)}')
                    else: action('tap', id='TabBar.Item.Search')
                check_parked()
            transition('main_search_tab_return', switch_tab)
            def refocus():
                action('tap', id=text_id); wait_id(close); time.sleep(.4)
                if start[1]-wait_id(dock)['frame'][1] < 40: raise RuntimeError('Keyboard did not lift on refocus')
                if text_value(text_id) != query: raise RuntimeError('Refocus changed the query')
                check_text_slot('refocused')
            transition('main_search_refocus', refocus)
            def scroll_dismiss():
                frame = wait_id(dock)['frame']
                # Swipe upward on results, not on the input or the keyboard.
                sx = round(frame[0]+frame[2]/2); sy = round(frame[1]-70)
                action('swipe', **{'from':f'{sx},{sy}', 'to':f'{sx},{max(120,sy-210)}', 'duration':.4})
                time.sleep(.55)
                if abs(wait_id(dock)['frame'][1]-start[1])<4: check_parked()
                else:
                    # Some stock results configurations do not dismiss on scroll.
                    save(root/'scroll-dismiss-not-reproduced.json', {'closeVisible':True,'dock':wait_id(dock)['frame']})
            transition('main_search_scroll_dismiss', scroll_dismiss)
            def close_main():
                frame = wait_id(close)['frame']
                action('tap', at=f'{round(frame[0]+frame[2]/2)},{round(frame[1]+frame[3]/2)}')
                wait_gone(dock); restored = wait_id(browse)['frame']
                time.sleep(.45)
                restored = wait_id(browse)['frame']
                if any(abs(start[i]-restored[i])>4 for i in range(4)):
                    raise RuntimeError(f'Cancel did not restore expanded Browse: {start} -> {restored}')
                save(root/'main-search-close-geometry.json', {'initial':start,'restored':restored})
            transition('main_search_close_tap', close_main)
        if a.section == 'sort-more':
            if a.playlist_uri:
                if not a.playlist_uri.startswith('spotify:playlist:'): raise RuntimeError('Expected spotify:playlist:… URI')
                sim('openurl', a.udid, a.playlist_uri)
            wait_id(LIST, 15); rest()
            group = 'Vitrine.PlaylistTrailingGroup'
            sort_row = 'Vitrine.PlaylistMenu.Sort'
            def open_more():
                # Right-most live slot belongs to More on this playlist.
                slots = req('find', **{'class':'SGRHeaderHostSlot'}).get('views', [])
                slots = [v for v in slots if v.get('shown') and v.get('enabled')]
                if not slots: raise RuntimeError('No visible interactive header slots')
                more = max(slots, key=lambda v:v['frame'][0])
                action('tap', **{'class':'SGRHeaderHostSlot','index':more['index']})
                wait_id(DROPDOWN); time.sleep(.8)
            def check_top_more():
                open_more()
                if shown(sort_row): raise RuntimeError('Duplicated Sort while standalone Sort visible')
                dismiss_timed_menu()
            transition('more_top', check_top_more)
            swipe(-220); wait_gone(SORT)
            def check_collapsed_more():
                open_more(); wait_id(sort_row, 8)
                holder = req('get', id=group, path='layer.hidden')
                if holder.get('value') not in (True, 1, '1'): raise RuntimeError(f'Collapsed source remained visible: {holder}')
                action('tap', id=sort_row)
                wait_id('Vitrine.PlaylistSort.Option', 8)
                if shown('Vitrine.Dropdown.DeferredStatus'): raise RuntimeError('Sort submenu displayed Loading')
                dismiss_timed_menu()
                holder = req('get', id=group, path='layer.hidden')
                if holder.get('value') not in (False, 0, '0'): raise RuntimeError(f'Collapsed source not restored: {holder}')
            transition('more_collapsed_to_sort', check_collapsed_more)
        if a.section in ('all','playlist'):
            if a.playlist_uri:
                if not a.playlist_uri.startswith('spotify:playlist:'): raise RuntimeError('Expected spotify:playlist:… URI')
                sim('openurl', a.udid, a.playlist_uri)
            wait_id(LIST, 15); native_rest = rest()
            save(root/'native-rest.json', {'offsetY':native_rest})
            transition('01_sort_collapse', lambda: swipe(-220))
            transition('02_sort_expand', rest)
            # Native top return must retain the sort affordance after any
            # delayed work has had time to run. No additional scroll here.
            time.sleep(2)
            assert_top(native_rest)
            snap(root/'02_top_after_settle')
            # A short pull must neither enter focus nor change the header's rest.
            def short():
                held_without_focus(swipe(46, .35, .45, probe=True), False)
                verify_short(native_rest)
            transition('03_pull_short', short)
            rest()
            def reverse():
                held_without_focus(swipe(110, .8, .65, reverse=True, probe=True), True)
                verify_short(native_rest)
            transition('04_pull_reverse', reverse)
            rest()
            def long():
                held_without_focus(swipe(110, .8, .65, probe=True), True)
                wait_id(DOCK, 6)
                wait_id(CLOSE, 6)
            transition('05_pull_release', long)
            def clear():
                action('type', text='jazz')
                wait_id(CLEAR, 5)
                action('tap', id=CLEAR)
                time.sleep(.5)
                if shown(CLEAR): raise RuntimeError('Native clear did not clear the field')
            transition('06_focus_clear', clear)
            def park_playlist():
                action('type', text='jazz')
                v = wait_id(LOCAL_TEXT)
                query = req('get', id=LOCAL_TEXT, index=v['index'], path='text').get('value')
                action('keyboard.dismiss')
                wait_id(CLOSE); wait_gone(LOCAL_BACK); wait_id(DOCK)
                v = wait_id(LOCAL_TEXT)
                if req('get', id=LOCAL_TEXT, index=v['index'], path='text').get('value') != query:
                    raise RuntimeError('Playlist keyboard dismissal changed the query')
                if shown(LIST): raise RuntimeError('Playlist search closed on keyboard dismissal')
                time.sleep(.45)
                save(root/'playlist-parked-slot.json', parked_geometry('Vitrine.LocalSearchPill', CLOSE))
            transition('07_playlist_keyboard_hide', park_playlist)
            def close():
                action('tap', id=CLOSE)
                verify_close(native_rest); wait_gone(CLOSE)
            transition('08_focus_close', close)
            def fast_release():
                rest()
                t = time.monotonic()
                result = swipe(115, .24, 0, probe=True)
                released = time.monotonic()
                held = result.get('held', {}).get('views', {})
                if held.get(DOCK) or held.get(CLOSE): raise RuntimeError('Fast pull focused before release')
                wait_id(DOCK, 6); wait_id(CLOSE, 6)
                save(root/'fast-release.json', {'swipeSeconds':released-t, 'dockObservedAfterDriverReturnSeconds':time.monotonic()-released})
                action('tap', id=CLOSE); verify_close(native_rest)
            transition('09_fast_pull_release', fast_release)
            snap(root/'08_playlist_after_close')
        if a.section in ('all','queue'):
            if not shown(EDIT) and not shown(EDIT_CLOSE):
                action('player.open'); wait_id('QueueButtonNowPlaying', 6)
                action('tap', id='QueueButtonNowPlaying'); wait_id(EDIT, 6)
            if shown(EDIT_CLOSE): action('tap', id=EDIT_CLOSE); wait_id(EDIT)
            transition('09_queue_edit', lambda: action('tap', id=EDIT))
            wait_id(EDIT_CLOSE)
            transition('10_queue_close', lambda: action('tap', id=EDIT_CLOSE))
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
