"""Collect notices for Folio and the libraries linked into the app."""
from pathlib import Path
import os, subprocess, re, tomllib

base = Path(__file__).resolve().parent.parent / 'Proofreading'
registry = Path(os.environ.get('CARGO_HOME',Path.home()/'.cargo'))/'registry/src'
deps = subprocess.check_output(['cargo','tree','--locked','--prefix','none','--edges','normal','--format','{p}'],cwd=base,text=True)
notices = {}
packages = []
for name in sorted(set(re.sub(r' \(.*','',l) for l in deps.splitlines())):
    if name.startswith('folio_proof '): continue
    crate,version = name.split(' v')
    path = next(registry.glob(f'*/{crate}-{version}'))
    info = tomllib.loads((path/'Cargo.toml').read_text())['package']
    packages.append(f"{name}   {info.get('license','')}   https://crates.io/crates/{crate}/{version}")
    for f in sorted(path.iterdir()):
        if not f.is_file() or not f.name.upper().startswith(('LICEN','COPYING','NOTICE','COPYRIGHT','UNLICENSE')): continue
        notices.setdefault(f.read_text(errors='replace').strip(),[]).append(name)
checkouts = base.parent / '.build' / 'checkouts'
swift = [checkouts / 'swift-markdown' / 'NOTICE.txt',
         checkouts / 'swift-markdown' / 'LICENSE.txt',
         checkouts / 'swift-cmark' / 'COPYING']
licenses = [(path.parent.name, path.read_text().strip()) for path in swift]
with (base/'Notices.txt').open('w') as out:
    print('Folio\n\n' + (base.parent / 'LICENSE').read_text().strip(), file=out)
    for library, contents in licenses:
        print(f'\n\n{library}\n\n{contents}', file=out)
    print('\n\nOffline proofreading\n', file=out)
    print('Folio uses Harper 3.2.0 by Automattic and contributors, licensed under Apache 2.0.\nhttps://github.com/Automattic/harper\n',file=out)
    print('Sources for the unmodified dependencies, including MPL-2.0 components, are available at the links below.\n',file=out)
    print('\n'.join(packages),file=out)
    for license, names in notices.items():
        print('\n\n'+' • '.join(names)+'\n\n'+license,file=out)
path = base / 'Notices.txt'
path.write_text('\n'.join(line.rstrip() for line in path.read_text().splitlines()) + '\n')
