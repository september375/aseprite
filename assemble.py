"""Assemble the extension and the self-contained Actions workflow. Python 3.10+."""
from pathlib import Path
import textwrap, zipfile, json, base64, os
root = Path(__file__).resolve().parent
os.chdir(root)
extension=Path('extension')
version=json.loads((extension/'package.json').read_text())['version']
dist=Path('out')
dist.mkdir(exist_ok=True)
units=[file.read_text('utf-8') for file in sorted(Path('lua').glob('*.lua'))]
units[3]+="S.godotHelper=[==[\n"+Path("ShadowHitboxes.gd").read_text('utf-8')+"]==]\n"
code=''.join(units)
(extension/'shadow.lua').write_text(code,encoding='utf-8',newline='\n')
with zipfile.ZipFile(dist/f'Shadow-Tools-{version}.aseprite-extension','w',zipfile.ZIP_DEFLATED) as z:
    for name in ['package.json','shadow.lua','logo.png']:
        z.write(extension/name,name)
base=Path('build/base.yml').read_text(encoding='utf-8')
base=base.replace('name: Aseprite (default','name: Shadow Edition '+version+' (Aseprite')
base=base.replace('run-name: Aseprite ','run-name: Shadow '+version+' · Aseprite ')
base=base.replace('    name: Aseprite ','    name: Shadow '+version+' · Aseprite ')
base=base.replace('PACKAGE: Aseprite-','PACKAGE: Shadow-'+version+'-Aseprite-')
base=base.replace(' + " (personal build)"',' + " (Shadow Edition '+version+')"')
base=base.replace('## Aseprite ','## Shadow '+version+' · Aseprite ')
base=base.replace(' | Personal build',' | Shadow Edition '+version+' | Personal build')
base=base.replace('Aseprite stable release tag including the leading v','Aseprite tag with leading v (patches target v1.3.18.7)')
base=base.replace('          shutil.copy2("source/EULA.txt", folder)','''          shutil.copy2("source/EULA.txt", folder)
          shutil.copy2("shadow/START.md", folder)
          tools = folder / "data/extensions/shadow-pixel-tools"
          if not (tools / "shadow.lua").is_file() or not (tools / "logo.png").is_file():
              raise SystemExit("Shadow Tools missing from packaged editor.")
          for variant in ("violet", "mint", "ice", "ember"):
              if not (folder / "data/extensions/shadow-theme" / variant / "theme.xml").is_file():
                  raise SystemExit("Theme variant not packaged: " + variant)''')
base=base.replace('          commit = subprocess.check_output(["git", "-C", "source", "rev-parse", "HEAD"],',
'''          # Verify the extension with the actual CLI from the packaged build.
          test = Path("shadow/test.lua").resolve()
          probe = cmd[:-1] + ["--batch", "--script", str(test)]
          result = subprocess.run(probe, cwd=tools, text=True, capture_output=True, timeout=90)
          print(result.stdout, result.stderr, sep="\\n")
          result.check_returncode()
          if "SHADOW_TESTS_OK" not in result.stdout + result.stderr:
              raise SystemExit("The in-editor Lua smoke test did not finish.")
          commit = subprocess.check_output(["git", "-C", "source", "rev-parse", "HEAD"],''')
assert 'SHADOW_TESTS_OK' in base and 'tools = folder' in base
parts=[]
def add_step(name,body):
    assert len(body) < 21000, name
    assert '$'+'{{' not in body
    parts.append("      - name: "+name+" · "+'$'+"{{ inputs.tag }}\n        shell: python\n        run: |\n"+textwrap.indent(body,'          ')+'\n\n')
def literal(raw):
    if "'''" not in raw:
        return "r'''"+raw+"'''"
    assert '"""' not in raw
    return 'r"""'+raw+'"""'
setup="""from pathlib import Path
import base64
base=Path("shadow/build")
ext=Path("shadow/extension")
base.mkdir(parents=True, exist_ok=True)
ext.mkdir(parents=True, exist_ok=True)
"""
for f in sorted(Path("build").glob("ase*.png")):
    text=base64.b64encode(f.read_bytes()).decode()
    setup+=f"(base/'{f.name}').write_bytes(base64.b64decode('''\n"+'\n'.join(textwrap.wrap(text,110))+"\n'''))\n"
setup+="(ext/'logo.png').write_bytes((base/'ase128.png').read_bytes())\n"
setup+="(ext/'package.json').write_text("+literal((extension/'package.json').read_text())+",encoding='utf-8')"
add_step('Prepare Shadow '+version+' icons and manifest',setup)
for i,(a,b,label) in enumerate([(0,2,'drawing tools'),(2,4,'Godot and terrain tools'),(4,6,'animation tools'),(6,8,'playtest and workspace')]):
    content=''.join(units[a:b])
    body="from pathlib import Path\nwith Path('shadow/extension/shadow.lua').open('"+("w" if not i else "a")+"',encoding='utf-8',newline='\\n') as out:\n    out.write("+literal(content)+")"
    add_step('Install '+label,body)
body='from pathlib import Path\n'
for src,path in [('tests/core.lua','test.lua'),('START.md','START.md')]:
    body+="Path('shadow/"+path+"').write_text("+literal(Path(src).read_text('utf-8'))+", encoding='utf-8')\n"
add_step('Prepare in-editor checks and instructions',body)
patch=Path('build/apply.py').read_text('utf-8')
patch=patch.replace('assets = Path(__file__).resolve().parent','assets = Path("shadow/build").resolve()')
patch=patch.replace('source = Path(sys.argv[1]).resolve()','source = Path("source").resolve()')
add_step('Patch native editor and themes',patch)
marker='      - name: Set up MSVC'
assert base.count(marker)==1
workflow=base.replace(marker,''.join(parts)+marker)
assert len(workflow.encode()) < 500000
path=dist/f'Shadow-{version}-Aseprite-v1.3.18.7.yml'
path.write_text(workflow,encoding='utf-8',newline='\n')
print(path, len(workflow.encode()),'bytes')

