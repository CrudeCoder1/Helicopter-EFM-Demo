"""Build the module from source with Visual Studio; never install or launch DCS."""
import argparse
import json
import os
from pathlib import Path
import subprocess
import sys

from assemble import safe_output

ROOT = Path(__file__).resolve().parents[1]


def output_root():
    config = json.loads((ROOT/'development-workdir.json').read_text(encoding='utf-8'))
    if config['schema'] != 1:
        raise ValueError('Unsupported output configuration')
    return safe_output(ROOT/config['directory']/'build')


def msbuild():
    vswhere = Path(os.environ.get('ProgramFiles(x86)', 'C:/Program Files (x86)'))/'Microsoft Visual Studio/Installer/vswhere.exe'
    result = subprocess.check_output([str(vswhere), '-latest', '-products', '*', '-requires',
        'Microsoft.VisualStudio.Component.VC.Tools.x86.x64', '-find', 'MSBuild/**/Bin/MSBuild.exe'], text=True)
    matches = [Path(p) for p in result.splitlines() if p.strip()]
    if not matches:
        raise ValueError('Install Visual Studio 2022 or newer with Desktop development with C++')
    return matches[0]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--native-bundle', type=Path, help='Explicit native-bundle.json from the separate native build')
    parser.add_argument('--native-bundle-sha256', help='Expected SHA-256 of the selected manifest')
    parser.add_argument('--configuration', choices=('Release', 'Debug'), default='Release')
    parser.add_argument('--flight-model-only', action='store_true')
    parser.add_argument('--tests-only', action='store_true', help='Build/run numerical tests without DCS')
    parser.add_argument('--rebuild', action='store_true')
    parser.add_argument('--build-root', type=Path, help='Fresh directory under the configured build workdir; refuses existing paths')
    args = parser.parse_args()
    if args.flight_model_only and args.tests_only:
        parser.error('Choose only one partial-build option')
    if not args.flight_model_only and not args.tests_only:
        if not args.native_bundle or not args.native_bundle_sha256:
            parser.error('Select --native-bundle and --native-bundle-sha256; partial builds need no bundle')
        from native_bundle import validate_bundle
        validate_bundle(args.native_bundle, args.native_bundle_sha256, args.configuration)
    output = output_root()/'native'
    if args.build_root:
        output = safe_output(args.build_root)
        if not output.is_relative_to(output_root()) or output.exists():
            parser.error('--build-root must be a fresh directory under the configured build workdir')
    project = ROOT/('tests/MathTests.vcxproj' if args.tests_only else
                    'Source/FlightModel/AH6L.vcxproj' if args.flight_model_only else 'AH6L.sln')
    command = [str(msbuild()), str(project), '/m', '/nr:false', '/nologo', '/verbosity:minimal',
               '/t:'+('Rebuild' if args.rebuild else 'Build'), '/p:Configuration='+args.configuration,
               '/p:Platform=x64', '/p:AH6LBuildRoot='+output.as_posix()+'/',
               '/p:PythonCommand="'+sys.executable+'"']
    if args.native_bundle:
        command += ['/p:NativeBundle='+args.native_bundle.absolute().as_posix(),
                    '/p:NativeBundleSHA256='+str(args.native_bundle_sha256)]
    output.mkdir(parents=True, exist_ok=True)
    with (output/('build_'+args.configuration+'.log')).open('w', encoding='utf-8') as log:
        process = subprocess.Popen(command, cwd=ROOT, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        for line in process.stdout:
            print(line, end='')
            log.write(line)
        code = process.wait()
    if code:
        raise SystemExit(code)
    print('Built binaries: '+str(output/'bin'/args.configuration))
    if not args.flight_model_only and not args.tests_only:
        print('Assembly receipt: '+str(output/'stage'/args.configuration/'latest.json'))


if __name__ == '__main__':
    main()
