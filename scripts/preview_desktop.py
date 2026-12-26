#!/usr/bin/env python3
"""Build/run native desktop checks and synthetic previews; never launches a backend."""
import argparse
import json
import os
import platform
from pathlib import Path
import plistlib
import shutil
import subprocess
import uuid
from build_macos import APP_SOURCES, ROOT


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--interactive', action='store_true')
    parser.add_argument('--build-only', action='store_true', help='Compile without launching checks or the interactive preview')
    parser.add_argument('--workbench-only', action='store_true', help='Render only the workbench and settings using synthetic sessions')
    parser.add_argument('--language-check', action='store_true', help='Check the language menu and render both localizations')
    parser.add_argument('--overview-only', action='store_true', help='Check overview resizing, filtering, paging and precision menus')
    parser.add_argument('--display-check', action='store_true', help='Open isolated test windows on every attached display')
    parser.add_argument('--native-fullscreen', action='store_true', help='With --display-check, temporarily enter and close native full screen on the main display')
    parser.add_argument('--composited', action='store_true', help='Capture only the synthetic workbench windows with their composited glass (--workbench-only)')
    parser.add_argument('--replay', action='store_true', help='Replay synthetic heartbeats and changing tasks on a native workbench and print process counters')
    parser.add_argument('--benchmark', action='store_true', help='Run optimized synthetic presentation benchmarks')
    parser.add_argument('--output', type=Path, default=ROOT / 'build/desktop-preview', help='Isolate a preview build and its screenshots')
    args = parser.parse_args()
    if args.composited and not (args.workbench_only or args.overview_only or args.language_check):
        parser.error('--composited requires --workbench-only or --overview-only')
    if args.native_fullscreen and not args.display_check:
        parser.error('--native-fullscreen requires --display-check')
    out = args.output.resolve()
    out.mkdir(parents=True, exist_ok=True)
    # Compile the actual app model and views with a synthetic-data entry point.
    app_source = out / 'AppLibrary.swift'
    app_source.write_text((ROOT / 'macos/App.swift').read_text().replace('@main\nstruct CodexPulseApp', 'struct CodexPulseApp'))
    bundle = out / 'Codex Pulse Preview.app'
    executable = bundle / 'Contents/MacOS/DesktopPreview'
    executable.parent.mkdir(parents=True, exist_ok=True)
    resources = bundle / 'Contents/Resources'
    engine = resources / 'backend/scripts/ambient-engine.mjs'
    engine.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(ROOT / 'scripts/ambient-engine.mjs', engine)
    subprocess.run(['node', str(ROOT / 'scripts/build_ambient_catalog.mjs'), str(resources / 'ambient-catalog.json')], check=True)
    sdk = os.environ.get('PULSE_MACOS_SDK') or subprocess.check_output(['xcrun', '--show-sdk-path'], text=True).strip()
    command = ['xcrun', 'swiftc', '-parse-as-library', '-D', 'PULSE_DESKTOP_PREVIEW', '-sdk', sdk]
    if args.benchmark or args.replay:
        command += ['-O']
    else:
        command += ['-whole-module-optimization']
    for framework in ['SwiftUI', 'AppKit', 'WidgetKit', 'JavaScriptCore', 'Security', 'Network']:
        command += ['-framework', framework]
    sources = [ROOT / 'macos/Shared.swift'] + [app_source if name == 'App' else ROOT / 'macos' / f'{name}.swift' for name in APP_SOURCES]
    sources.extend(ROOT / 'tests' / name for name in ['DesktopSurfaceChecks.swift', 'WorkbenchChecks.swift', 'LanguageChecks.swift', 'PerformanceChecks.swift', 'WorkbenchReplay.swift'])
    subprocess.run(command + list(map(str, sources)) + ['-o', str(executable)], check=True)
    with (bundle / 'Contents/Info.plist').open('wb') as stream:
        plistlib.dump({'CFBundleIdentifier': 'local.qiushan.CodexPulse.DesktopPreview', 'CFBundleName': 'Codex Pulse Preview', 'CFBundleExecutable': 'DesktopPreview', 'CFBundlePackageType': 'APPL', 'NSHighResolutionCapable': True}, stream)
    subprocess.run(['codesign', '--force', '--sign', '-', str(bundle)], check=True)
    if args.build_only:
        print(bundle)
    elif args.language_check:
        subprocess.run([str(executable), str(out/'images'), '--language-check'] + (['--composited'] if args.composited else []), check=True)
    elif args.display_check:
        subprocess.run([str(executable), '--display-check'] + (['--native-fullscreen'] if args.native_fullscreen else []), check=True)
    elif args.overview_only:
        subprocess.run([str(executable), str(out / 'images'), '--overview-preview'] + (['--composited'] if args.composited else []), check=True)
    elif args.replay:
        subprocess.run([str(executable), "--replay"], check=True)
    elif args.benchmark:
        subprocess.run([str(executable), '--benchmark'], check=True)
    elif args.workbench_only:
        subprocess.run([str(executable), str(out / 'images'), '--workbench-only'] + (['--composited'] if args.composited else []), check=True)
    elif args.interactive:
        subprocess.Popen([str(executable), '--interactive'], stdout=subprocess.DEVNULL, stderr=(out / 'interactive.log').open('w'))
        print(bundle)
    else:
        subprocess.run([str(executable), str(out / 'images')], check=True)
        if int(platform.mac_ver()[0].split('.')[0]) < 15:
            print('Cold-launch scene check requires macOS 15+; native surface checks completed.')
            return
        # Use the same Launch Services open-application event as the installed app.
        # A bare executable launch need not present a singleton SwiftUI Window.
        report = out / f'startup-check-{uuid.uuid4().hex}.json'
        subprocess.run(['/usr/bin/open', '-n', '-W', str(bundle), '--args', '--startup-check', '--startup-report', str(report)], check=True, timeout=20)
        state = json.loads(report.read_text())
        assert state == {'sidebarEnabled': True, 'handleVisible': True}, state
        print('PASS: cold SwiftUI launch with saved enabled sidebar', flush=True)


if __name__ == '__main__':
    main()
