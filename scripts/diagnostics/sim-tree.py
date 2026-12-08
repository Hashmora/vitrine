#!/usr/bin/env python3
"""Save the visible Vitrine UI tree from SG_DRIVER on Enter, without moving the UI."""
import argparse
from datetime import datetime
from pathlib import Path
import urllib.error
import urllib.request


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--port', type=int, default=8087)
    parser.add_argument('--output', type=Path, default=Path.home() / 'Downloads')
    args = parser.parse_args()
    if not 1 <= args.port <= 65535:
        parser.error('port must be in 1..65535')
    folder = args.output.expanduser() / ('vitrine-trees-' + datetime.now().strftime('%Y%m%d-%H%M%S-%f'))
    folder.mkdir(parents=True, exist_ok=False)
    url = f'http://127.0.0.1:{args.port}/tree'
    print(f'SG_DRIVER: {url}\nOutput: {folder}\nEnter = dump current screen; q = quit. No UI actions.')
    count = 0
    try:
        while True:
            command = input('> ').strip()
            if command.lower() == 'q':
                break
            if command:
                print('Press Enter to capture, or q to quit.')
                continue
            try:
                request = urllib.request.Request(url, headers={'X-Phone-Driver': '1'})
                with urllib.request.urlopen(request, timeout=20) as response:
                    tree = response.read().decode('utf-8', errors='replace')
                # /tree includes the mod preferences after the UI hierarchy.
                # Save only the requested screen tree, not the preference dump.
                tree = tree.split('\n== mod\n', 1)[0].rstrip() + '\n'
                if '== window ' not in tree:
                    print('No view tree returned. Is Vitrine running with SG_DRIVER=1?')
                    continue
                count += 1
                path = folder / f'{count:03d}-{datetime.now().strftime("%H%M%S-%f")}.txt'
                path.write_text(tree, encoding='utf-8')
                print(f'Saved: {path} ({len(tree.splitlines())} lines)')
            except (OSError, urllib.error.URLError, ValueError) as error:
                print(f'Capture failed: {error}. Retry with Enter.')
    except (EOFError, KeyboardInterrupt):
        print()
    print(f'Captured {count} tree(s). Directory: {folder}')


if __name__ == '__main__':
    main()
