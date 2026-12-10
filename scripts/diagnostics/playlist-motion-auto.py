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
TRAILING_GLASS = 'Vitrine.SharedNavigationTrailingGlass'
DROPDOWN = 'Vitrine.Dropdown.Panel'
LIBRARY_SEARCH = 'Components.Header.UI.Toolbar.SearchField'
LIBRARY_LIST = 'YourLibraryContent.collectionView'
DJ_BACK = 'Vitrine.Dropdown.DJBack'
DURATION = 'now-playing-bar-duration'
EDIT = 'queue-edit-button'
EDIT_CLOSE = 'queue-close-edit-button'


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--udid', default='ED66415E-FC8E-44EA-B306-33BB985B9CE8')
    p.add_argument('--port', type=int, default=8087)
    p.add_argument('--playlist-uri', help='Optional Spotify playlist URI to open automatically; otherwise use the current playlist.')
    p.add_argument('--section', choices=('all', 'playlist', 'queue', 'sort', 'library-create', 'sort-more', 'main-search', 'dj-preview', 'library-search', 'shared-header', 'shared-header-coverage', 'chrome-more'), default='all')
    p.add_argument('--library-tab-title', default='Your Library', help='Localized library tab title for the library-search check.')
    p.add_argument('--library-playlists-title', default='Playlists', help='Localized Library Playlists filter for shared-header capture.')
    p.add_argument('--home-tab-title', default='Home')
    p.add_argument('--search-tab-title', default='Search')
    p.add_argument('--folder-row-id', default='Folder.Row.Library')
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
        url = f'http://127.0.0.1:{a.port}/{cmd}?' + urllib.parse.urlencode(params, quote_via=urllib.parse.quote)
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
    def shared_host_identity():
        hosts = [v for v in req('find', id=HOST).get('views', []) if v.get('shown')]
        if len(hosts) != 1:
            raise RuntimeError(f'Expected exactly one visible window toolbar: {hosts}')
        desc = req('get', id=HOST, index=hosts[0]['index'], path='description')
        address = re.search(r'0x[0-9a-fA-F]+', str(desc.get('value')))
        if not address:
            raise RuntimeError(f'Cannot identify shared window host: {desc}')
        return address.group(0)
    def shared_header_residue():
        return {identifier: [v for v in req('find', id=identifier).get('views', []) if v.get('shown')]
                for identifier in ('Vitrine.SharedNavigationOutgoing', 'Vitrine.SharedNavigationTransitionLens')}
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
               HOST, TRAILING_GLASS, 'Vitrine.SharedNavigationOutgoing', 'Vitrine.HomeFilter', 'YourLibraryFolderHeader.back', 'YourLibraryFolderHeader.contextMenu', 'now-playing-minimize-button', 'mobile-nowplaying-close-button', 'Vitrine.PlaylistTrailingGroup', DOCK, CLOSE, CLEAR, LOCAL_BACK, LOCAL_TEXT, PREVIEW, BLUR, EDIT, EDIT_CLOSE,
               DROPDOWN, 'Vitrine.Dropdown.DeferredStatus', 'Vitrine.PlaylistMenu.Sort', 'YourLibraryHeader.plus', DURATION, 'Components.UI.ProgressBarUnitNowPlaying', 'SPTNowPlayingSliderV2',
               '_backgroundViewContainer', 'Components.Header.UI.ArtworkImage',
               'Vitrine.LegacyBrowseSearchPill', 'Vitrine.LegacySearchInputDock',
               'Vitrine.LegacySearchClose', 'Vitrine.LegacySearchMagnifier',
               'SearchBarSearch.TextField', 'SearchBarSearch.Placeholder', 'SearchBarSearch.Suffix',
               'Vitrine.LegacySearchFieldBacking', 'Vitrine.LocalSearchPill', 'Vitrine.LegacyTabBarHost',
               'Components.UI.SideDrawerButton', 'SearchToolBar.AccessoryItem.ScannablesButton',
               'Vitrine.SearchToolbarGlass', 'Vitrine.PlaylistSort.Option', LIBRARY_SEARCH, LIBRARY_LIST,
               DJ_BACK, 'Vitrine.Dropdown.DJPicker', 'Vitrine.Dropdown.More', 'Vitrine.Dropdown.Back')
        for identifier in ids:
            r = req('find', id=identifier); geometry[identifier] = {'find':r}
            for v in r.get('views', [])[:3]:
                paths = ['frame', 'bounds', 'alpha', 'hidden', 'layer.hidden', 'layer.animationKeys', 'layer.presentationLayer.frame']
                if identifier in ('SearchBarSearch.TextField', 'SearchBarSearch.Placeholder', 'SearchBarSearch.Suffix'):
                    paths += ['textContainerInset', 'textContainer.lineFragmentPadding']
                if identifier in (LIST, 'SPTFreeTierPlaylistSearchTableView', LIBRARY_LIST):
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
        legacy = shown('Vitrine.LegacyTabBarHost')
        if legacy:
            host = legacy['frame']
            lead = leading_circle()['frame']
            margin = 20
        else:
            system = req('find', **{'class':'SGRTabBarHost'}).get('views', [])
            live = next((v for v in system if v.get('shown')), None)
            if not live: raise RuntimeError('No visible system tab bar host')
            host = live['frame']
            margin = 21
            lead = [host[0]+margin, host[1]+7, 48, 48]
        frame = wait_id(pill)['frame']
        close = wait_id(close_id)['frame']
        expected_close = [host[0]+host[2]-margin-lead[3], lead[1], lead[3], lead[3]]
        expected = [lead[0]+lead[2]+8, lead[1], expected_close[0]-8-(lead[0]+lead[2]+8), lead[3]]
        if any(abs(x-y)>3 for x,y in zip(close,expected_close)):
            raise RuntimeError(f'Parked close is outside trailing slot: {close}; expected {expected_close}')
        if any(abs(x-y)>3 for x,y in zip(frame,expected)):
            raise RuntimeError(f'Parked search is outside composed slot: {frame}; expected {expected}')
        return {'pill':frame, 'expected':expected, 'lead':lead, 'host':host, 'close':close, 'expectedClose':expected_close,
                'look':'legacy' if legacy else 'system'}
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
        if a.section == 'library-search':
            if not shown('YourLibraryHeader.search') and not shown(DOCK):
                action('tab', title=a.library_tab_title)
            def field_text():
                v = wait_id(LIBRARY_SEARCH)
                return req('get', id=LIBRARY_SEARCH, index=v['index'], path='text').get('value')
            def open_library():
                if not shown(DOCK): action('tap', id='YourLibraryHeader.search')
                wait_id(DOCK, 10); wait_id(LIBRARY_SEARCH, 10); wait_id(CLOSE)
                action('tap', id=LIBRARY_SEARCH)
                action('type', text='jazz')
                time.sleep(.45)
            transition('library_search_focus', open_library)
            query = field_text()
            focused = wait_id(DOCK)['frame']
            if not query: raise RuntimeError('No library query entered')
            def park_library():
                action('keyboard.dismiss')
                time.sleep(.65)
                if field_text() != query: raise RuntimeError('Library query was lost on keyboard dismissal')
                dock = wait_id(DOCK)
                parked = req('get', id=DOCK, index=dock['index'], path='keyboardParked')
                if str(parked.get('value')).lower() not in ('1','true','yes'):
                    raise RuntimeError(f'Library dock did not park: {parked}')
                geometry = parked_geometry('Vitrine.LocalSearchPill', CLOSE)
                if dock['frame'][1]-focused[1] < 40:
                    raise RuntimeError('No software keyboard lift; enable software keyboard with scripts/sim-keyboard.sh')
                save(root/'library-parked-slot.json', geometry)
            transition('library_search_keyboard_hide', park_library)
            def refocus_library():
                action('tap', id=LIBRARY_SEARCH)
                time.sleep(.55)
                if field_text() != query: raise RuntimeError('Library query was lost on refocus')
                frame = wait_id(DOCK)['frame']
                if abs(frame[1]-focused[1]) > 8 or abs(frame[2]-focused[2]) > 8:
                    raise RuntimeError(f'Library dock did not return above keyboard: {focused} -> {frame}')
            transition('library_search_refocus', refocus_library)
            transition('library_search_keyboard_hide_again', park_library)
            def close_library():
                action('tap', id=CLOSE)
                wait_gone(DOCK, 8)
                wait_id('YourLibraryHeader.search', 8)
            transition('library_search_close', close_library)
        if a.section == 'dj-preview':
            # Start on DJ Now Playing; use actual driver touches throughout.
            # Verify a round trip without selecting a voice or replaying root.
            picker = 'Vitrine.Dropdown.DJPicker'
            def panel_state():
                panels = [v for v in req('find', id=DROPDOWN).get('views', []) if v.get('shown')]
                out = {}
                for panel in panels:
                    desc = req('get', id=DROPDOWN, index=panel['index'], path='description').get('value', '')
                    address = re.search(r'0x[0-9a-fA-F]+', str(desc))
                    if not address: raise RuntimeError(f'No panel identity in {desc}')
                    offset = req('get', id=DROPDOWN, index=panel['index'], path='scroll.contentOffset')
                    if not offset.get('ok'): raise RuntimeError(f'Cannot inspect panel scroll offset: {offset}')
                    out[address.group(0)] = {'frame':panel['frame'], 'offset':offset.get('value')}
                return out
            def wait_log(message, since):
                deadline = time.monotonic()+10
                while time.monotonic() < deadline:
                    logs = req('log', since=since)
                    if message in json.dumps(logs): return logs
                    time.sleep(.12)
                raise RuntimeError(f'Missing hosted transition: {message}')
            def enter_more():
                if not shown(DROPDOWN): action('tap', id='Context menu')
                wait_id('Vitrine.Dropdown.More', 10)
                if shown(picker): raise RuntimeError('DJ picker incorrectly promoted to root')
                before = set(panel_state())
                action('tap', id='Vitrine.Dropdown.More')
                wait_id(picker, 10)
                time.sleep(.5)
                after = panel_state()
                if len(set(after)-before) != 1: raise RuntimeError(f'More panel not found: {after}')
            transition('dj_root_to_more', enter_more)
            more = panel_state()
            def open_dj_picker():
                start_log = req('log').get('last', 0)
                action('tap', id=picker)
                logs = wait_log('DJ voice picker morphed from More panel', start_log)
                wait_id(DJ_BACK, 10)
                time.sleep(.5)
                after = panel_state()
                if set(more) != set(after): raise RuntimeError(f'DJ picker replaced the More stack: {more} -> {after}')
                save(root/'dj-hosted-transition.json', {'before':more,'after':after,'log':logs})
            def back_to_more():
                start_log = req('log').get('last', 0)
                action('tap', id=DJ_BACK)
                logs = wait_log('DJ voice picker returning to More panel', start_log)
                wait_gone(DJ_BACK, 8)
                wait_id(picker, 8)
                wait_id('Vitrine.Dropdown.Back', 8)
                time.sleep(.55)
                after = panel_state()
                if set(more) != set(after): raise RuntimeError(f'DJ Back replaced the stack: {more} -> {after}')
                for key in more:
                    if any(abs(x-y)>3 for x,y in zip(more[key]['frame'],after[key]['frame'])):
                        raise RuntimeError(f'DJ Back did not restore More geometry: {more} -> {after}')
                    if more[key]['offset'] != after[key]['offset']:
                        raise RuntimeError(f'DJ Back changed scroll position: {more} -> {after}')
                save(root/'dj-hosted-return.json', {'before':more,'after':after,'log':logs})
            transition('dj_more_to_voice_picker', open_dj_picker)
            transition('dj_voice_picker_back_to_more', back_to_more)
            # A second trip catches stale native-page ownership and delayed
            # preview callbacks which could overwrite the restored More rows.
            transition('dj_more_to_voice_picker_again', open_dj_picker)
            transition('dj_voice_picker_back_to_more_again', back_to_more)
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
        if a.section == 'shared-header':
            action('tab', title=a.library_tab_title)
            wait_id(HOST, 10)
            wait_id('YourLibraryHeader.search', 10)
            def header_state():
                pane = wait_id(TRAILING_GLASS)
                desc = req('get', id=TRAILING_GLASS, index=pane['index'], path='description')
                address = re.search(r'0x[0-9a-fA-F]+', str(desc.get('value')))
                if not address: raise RuntimeError(f'Cannot identify shared pane: {desc}')
                slots = req('find', **{'class':'SGRHeaderHostSlot'}).get('views', [])
                slots = [v for v in slots if v.get('shown') and v.get('enabled')]
                return {'pane':pane['frame'], 'identity':address.group(0), 'host':shared_host_identity(), 'slots':slots}
            def sample_motion(name):
                # Record the compositor without /find traversals on the app's
                # main thread. The old 30 Hz polling could itself cause hitches.
                time.sleep(.85)
                after = header_state()
                residue = shared_header_residue()
                save(root/(name+'-frames.json'), {'mode':'video-only', 'after':after, 'residue':residue})
                if any(residue.values()):
                    raise RuntimeError(f'Stale toolbar transition views after {name}: {residue}')
            def playlist_rows():
                rows = req('find', id='Playlist.Row.Library').get('views', [])
                return [v for v in rows if v.get('shown') and v['frame'][1]>120 and v['frame'][1]+v['frame'][3]<650]
            time.sleep(.8)
            if not playlist_rows():
                chip_query = {'class':'EncoreConsumerMobile_BaseKit.FilterChipView', 'label':a.library_playlists_title}
                chips = req('find', **chip_query).get('views', [])
                chip = next((v for v in chips if v.get('shown')), None)
                if chip:
                    action('tap', **chip_query, index=chip['index'])
                    time.sleep(.8)
            initial_header = header_state()
            if len(initial_header['slots']) < 3:
                raise RuntimeError(f'Expected the three Library actions: {initial_header}')
            def open_library_playlist():
                rows = playlist_rows()
                if not rows: raise RuntimeError('No visible playlist in the Library after checking the Playlists filter')
                action('tap', id='Playlist.Row.Library', index=rows[0]['index'])
                sample_motion('push')
                wait_id(LIST, 15)
            transition('shared_header_library_push', open_library_playlist)
            playlist_header = header_state()
            if playlist_header['identity'] != initial_header['identity'] or playlist_header['host'] != initial_header['host']:
                raise RuntimeError('Push replaced the shared glass')
            library_only = {'YourLibraryHeader.search', 'YourLibraryHeader.plus'}
            stale = [v for v in playlist_header['slots'] if v.get('id') in library_only]
            if stale: raise RuntimeError(f'Library-only actions survived playlist push: {stale}')
            def pop_to_library():
                slots = header_state()['slots']
                back = min(slots, key=lambda v:v['frame'][0])
                if back['frame'][0]>60: raise RuntimeError('No leading Back slot')
                action('tap', **{'class':'SGRHeaderHostSlot','index':back['index']})
                sample_motion('pop')
                wait_id('YourLibraryHeader.search', 10)
            transition('shared_header_library_pop', pop_to_library)
            restored = header_state()
            save(root/'shared-header-roundtrip.json', {'initial':initial_header,'playlist':playlist_header,'restored':restored})
            if restored['identity'] != initial_header['identity'] or restored['host'] != initial_header['host'] or len(restored['slots']) != len(initial_header['slots']):
                raise RuntimeError('Back failed to restore the Library toolbar')
            if any(abs(x-y)>3 for x,y in zip(initial_header['pane'],restored['pane'])):
                raise RuntimeError('Back did not restore Library geometry')
            a_right = sum(initial_header['pane'][::2]); b_right = sum(playlist_header['pane'][::2])
            if abs(a_right-b_right)>3: raise RuntimeError(f'Trailing anchor moved: {a_right} -> {b_right}')
        if a.section == 'shared-header-coverage':
            results = {}
            route_log_start = req('state').get('logSeq', 0)
            window_hosts = set()
            library_only = {'YourLibraryHeader.search', 'YourLibraryHeader.plus'}
            player_only = {'now-playing-minimize-button', 'mobile-nowplaying-close-button'}
            def hosted_slot(identifiers, seconds=8):
                end = time.monotonic()+seconds
                while time.monotonic()<end:
                    slots = req('find', **{'class':'SGRHeaderHostSlot'}).get('views', [])
                    for v in slots:
                        if v.get('shown') and v.get('enabled') and v.get('id') in identifiers:
                            return v
                    time.sleep(.2)
                raise RuntimeError(f'No hosted slot for {identifiers}')
            def record(name, run, check):
                transition(name, run)
                try:
                    slot = check()
                    time.sleep(.45)
                    host = shared_host_identity()
                    window_hosts.add(host)
                    slots = [v for v in req('find', **{'class':'SGRHeaderHostSlot'}).get('views', [])
                             if v.get('shown') and v.get('enabled')]
                    visible_ids = {v.get('id') for v in slots}
                    forbidden = set()
                    if name in ('header_home', 'header_search', 'header_folder', 'header_player'):
                        forbidden |= library_only
                    if name != 'header_player':
                        forbidden |= player_only
                    if visible_ids & forbidden:
                        raise RuntimeError(f'Stale actions on {name}: {visible_ids & forbidden}')
                    if len(window_hosts) != 1:
                        raise RuntimeError(f'Toolbar recreated across routes: {window_hosts}')
                    residue = shared_header_residue()
                    if any(residue.values()):
                        raise RuntimeError(f'Stale transition layers on {name}: {residue}')
                    results[name] = {'status':'passed', 'slot':slot, 'host':host, 'slots':slots}
                except RuntimeError as err:
                    results[name] = {'status':'failed','error':str(err)}
                save(root/'shared-header-coverage.json', results)
            record('header_home', lambda:action('tab', title=a.home_tab_title),
                   lambda:hosted_slot(('Vitrine.HomeFilter',)))
            record('header_search', lambda:action('tab', title=a.search_tab_title),
                   lambda:hosted_slot(('Components.UI.SideDrawerButton',)))
            record('header_library', lambda:action('tab', title=a.library_tab_title),
                   lambda:hosted_slot(('YourLibraryHeader.search',)))
            folder = shown(a.folder_row_id)
            if not folder:
                rows = req('find', label='. Folder', contains=1).get('views', [])
                folder = next((v for v in rows if v.get('shown') and v.get('id')), None)
            if folder:
                def open_folder():
                    x,y,w,h = folder['frame']
                    action('tap', at=f'{round(x+w/2)},{round(y+h/2)}')
                record('header_folder', open_folder, lambda:hosted_slot(('YourLibraryFolderHeader.back',)))
                if results['header_folder']['status']=='passed':
                    back = results['header_folder']['slot']
                    record('header_folder_back', lambda:action('tap', **{'class':'SGRHeaderHostSlot','index':back['index']}),
                           lambda:hosted_slot(('YourLibraryHeader.search',)))
            else:
                results['header_folder'] = {'status':'skipped','reason':'No visible folder row in the current Library'}
            record('header_player', lambda:action('player.open'),
                   lambda:hosted_slot(('now-playing-minimize-button','mobile-nowplaying-close-button')))
            if results['header_player']['status']=='passed':
                record('header_player_back', lambda:action('player.close'),
                       lambda:hosted_slot(('YourLibraryHeader.search',)))
            save(root/'shared-header-coverage.json', results)
            save(root/'shared-header-route-log.json', req('log', since=route_log_start))
            if any(v['status']=='failed' for v in results.values()):
                raise RuntimeError('One or more toolbar coverage checks failed; see shared-header-coverage.json')
        if a.section == 'chrome-more':
            # Run with Legacy Chrome selected and a playing track. The same
            # actual finger swipe must scroll More without firing a row.
            if shown(DROPDOWN): dismiss_timed_menu()
            if not shown('Context menu'):
                action('player.open')
            wait_id('Context menu', 8)
            def panel_map():
                panels = {}
                for v in req('find', id=DROPDOWN).get('views', []):
                    if not v.get('shown'): continue
                    desc = req('get', id=DROPDOWN, index=v['index'], path='description')
                    address = re.search(r'0x[0-9a-fA-F]+', str(desc.get('value', '')))
                    if address: panels[address.group(0)] = v
                return panels
            def field(v, path):
                reply = req('get', id=DROPDOWN, index=v['index'], path=path)
                if not reply.get('ok'): raise RuntimeError(f'{path}: {reply}')
                return reply.get('value')
            chrome_parent = {}
            def open_chrome_more():
                action('tap', id='Context menu')
                wait_id('Vitrine.Dropdown.More', 10)
                time.sleep(.45)
                before = panel_map()
                chrome_parent.update(before)
                action('tap', id='Vitrine.Dropdown.More')
                deadline = time.monotonic()+8
                while time.monotonic() < deadline:
                    added = set(panel_map())-set(before)
                    if len(added)==1:
                        address = next(iter(added))
                        time.sleep(.6)
                        current = panel_map()
                        parent_alphas = {key: float(field(current[key], 'alpha')) for key in before if key in current}
                        if set(parent_alphas) != set(before) or any(abs(alpha-1)>0.01 for alpha in parent_alphas.values()):
                            raise RuntimeError(f'Chrome parent lost opacity: {parent_alphas}')
                        offsets = {key: float(field(current[key], 'stackOffset')) for key in parent_alphas}
                        borders = {key: float(field(v, 'layer.borderWidth')) for key,v in current.items()}
                        if any(abs(v-8)>0.05 for v in offsets.values()) or not offsets:
                            raise RuntimeError(f'Chrome parent did not recede: {offsets}')
                        if any(abs(v-1)>0.01 for v in borders.values()):
                            raise RuntimeError(f'Chrome perimeter missing: {borders}')
                        save(root/'chrome-more-anchors.json', {'parentAlphas':parent_alphas,
                             'parentStackOffsets':offsets,'borderWidths':borders,
                             'rootSources': {key: field(current[key], 'chromeSource') for key in parent_alphas},
                             'submenuSource':field(current[address], 'chromeSource')})
                        return address
                    time.sleep(.15)
                raise RuntimeError('No new More panel')
            more_address = []
            transition('chrome_more_open', lambda: more_address.append(open_chrome_more()))
            def check_scroll():
                address = more_address[0]
                def front():
                    panel = panel_map().get(address)
                    if not panel: raise RuntimeError('More panel was dismissed or recreated')
                    return panel
                v = front()
                if str(field(v,'elasticEnabled')).lower() not in ('1','true','yes'):
                    raise RuntimeError('Shared legacy gestures inactive; check mode and Reduce Motion')
                if str(field(v,'scroll.scrollEnabled')).lower() not in ('1','true','yes'):
                    save(root/'chrome-more-scroll.json', {'status':'not-tested','reason':'More content fits viewport'})
                    return
                def offset():
                    val = field(front(),'scroll.contentOffset')
                    nums = re.findall(r'[-+]?\d+(?:\.\d+)?', str(val))
                    if len(nums)!=2: raise RuntimeError(f'Cannot read scroll offset: {val}')
                    return float(nums[1])
                x,y,w,h = v['frame']
                sx=round(x+w*.5); upper=round(y+h*.28); lower=round(y+h*.78)
                start=offset()
                action('swipe', **{'from':f'{sx},{lower}','to':f'{sx},{upper}','duration':.55})
                time.sleep(.8); down=offset()
                action('swipe', **{'from':f'{sx},{upper}','to':f'{sx},{lower}','duration':.55})
                time.sleep(.8); back=offset()
                save(root/'chrome-more-scroll.json', {'status':'passed' if down>start+1 and back<down-1 else 'failed',
                                                      'before':start,'scrolled':down,'returned':back,'panel':address})
                if down<=start+1 or back>=down-1:
                    raise RuntimeError(f'More did not scroll both ways: {start}, {down}, {back}')
            transition('chrome_more_scroll', check_scroll)
            def check_back():
                wait_id('Vitrine.Dropdown.Back', 5)
                action('tap', id='Vitrine.Dropdown.Back')
                deadline=time.monotonic()+5
                while time.monotonic()<deadline:
                    current=panel_map()
                    if set(current)==set(chrome_parent):
                        offsets={key:float(field(v,'stackOffset')) for key,v in current.items()}
                        alphas={key:float(field(v,'alpha')) for key,v in current.items()}
                        if all(abs(v)<0.05 for v in offsets.values()) and all(abs(v-1)<0.01 for v in alphas.values()):
                            save(root/'chrome-more-back.json', {'offsets':offsets,'alphas':alphas})
                            return
                    time.sleep(.15)
                raise RuntimeError('Chrome parent did not restore after Back')
            transition('chrome_more_back', check_back)
            transition('chrome_root_close', dismiss_timed_menu)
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
