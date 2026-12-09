#!/usr/bin/env python3
"""Capture player and audio output lifecycle for Pause, Resume, and optionally Next.

Uses the existing simulator SG_DRIVER. No DSP settings or volume are changed.
This tests output lifetime, not the acoustic amplitude of the tail.
"""
import argparse
import datetime as dt
import json
import re
from pathlib import Path
import time
import urllib.parse
import urllib.request


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--port', type=int, default=8087)
    p.add_argument('--hold', type=float, default=4.0)
    p.add_argument('--compare-next', action='store_true')
    p.add_argument('--verify-tail', action='store_true', help='Require completed tail with nonzero DSP and wet frames; hold >= 8')
    p.add_argument('--output', type=Path, default=Path.home() / 'Downloads')
    a = p.parse_args()
    if not 1 <= a.port <= 65535 or not 1 <= a.hold <= 10:
        p.error('port must be 1..65535; hold must be 1..10 seconds')
    if a.verify_tail and a.hold < 8:
        p.error('--verify-tail requires --hold >= 8')
    lines = []
    root = a.output.expanduser() / ('vitrine-reverb-pause-' + dt.datetime.now().strftime('%Y%m%d-%H%M%S-%f'))
    root.mkdir(parents=True)
    events = []
    start = time.monotonic()
    seq = None
    began = False

    def req(cmd, **params):
        url = f'http://127.0.0.1:{a.port}/{cmd}?' + urllib.parse.urlencode(params)
        with urllib.request.urlopen(urllib.request.Request(url, headers={'X-Phone-Driver': '1'}), timeout=12) as res:
            data = json.load(res)
        if data.get('ok') is False:
            raise RuntimeError(f'{cmd}: {data}')
        return data

    def stamp():
        return round(time.monotonic() - start, 4)

    def capture(phase, seconds):
        until = time.monotonic() + seconds
        while time.monotonic() < until:
            events.append({'at': stamp(), 'phase': phase, 'state': req('state')})
            time.sleep(.15)

    def action(cmd, **params):
        events.append({'at': stamp(), 'action': cmd, 'params': params, 'result': req(cmd, **params)})

    def wait_playing(target, seconds=4):
        until = time.monotonic() + seconds
        while time.monotonic() < until:
            state = req('state')
            events.append({'at': stamp(), 'phase': 'wait', 'state': state})
            now = state.get('nowPlaying') or {}
            if now.get('playing') is target and (target or now.get('paused')):
                return
            time.sleep(.15)
        raise RuntimeError(f'player did not reach playing={target}')

    try:
        initial = req('state')
        seq = initial['logSeq']
        if not (initial.get('nowPlaying') or {}).get('playing'):
            raise RuntimeError('Start from a playing track with Reverb already enabled; the script never enables effects itself.')
        if initial.get('player'):
            action('player.close')
            time.sleep(.5)
        controls = req('find', id='SPTNowPlayingPlayButton').get('views', [])
        control = next((v for v in controls if v.get('shown')), None)
        if not control:
            raise RuntimeError('Visible mini-player Play/Pause button not found.')
        capture('before-pause', 1)
        began = True
        action('tap', id='SPTNowPlayingPlayButton', index=control['index'])
        wait_playing(False)
        capture('paused', a.hold)
        action('play')
        wait_playing(True)
        capture('resumed', 2)
        if a.compare_next:
            action('next')
            capture('next', a.hold)
    finally:
        try:
            if began and (req('state').get('nowPlaying') or {}).get('paused'):
                action('play')
        except Exception as error:
            events.append({'restore_error': str(error)})
        if seq is not None:
            try:
                logs = req('log', since=seq)
                (root / 'log.json').write_text(json.dumps(logs, indent=2, ensure_ascii=False) + '\n')
                lines = [line for line in logs.get('lines', []) if any(x in line.get('text', '').lower() for x in ('audio:', 'dsp:', 'reverb'))]
                (root / 'audio-log.json').write_text(json.dumps(lines, indent=2, ensure_ascii=False) + '\n')
            except Exception as error:
                events.append({'log_error': str(error)})
        (root / 'timeline.json').write_text(json.dumps(events, indent=2, ensure_ascii=False) + '\n')
        print(f'Saved: {root}')
    if a.verify_tail:
        texts = [line.get('text', '') for line in lines]
        begin = next((i for i, t in enumerate(texts) if 'reverb tail began' in t), None)
        if begin is None:
            raise RuntimeError('No logical tail start; inspect lifecycle availability and Reverb settings')
        end = next((t for t in texts[begin+1:] if 'reverb tail ended' in t), '')
        m = re.search(r'decay complete.*status=0 input_frames=(\d+) dsp_frames=(\d+) wet_frames=(\d+)', end)
        if not m or not all(int(n) > 0 for n in m.groups()):
            raise RuntimeError(f'Tail render proof failed: {end or "no completed tail"}')
        print('Tail render proof passed (nonzero DSP blocks, not an acoustic recording)')


if __name__ == '__main__':
    main()
