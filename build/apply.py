"""Apply only to a disposable Aseprite checkout before CMake configuration."""
from pathlib import Path
import sys, json, shutil, struct, re
import xml.etree.ElementTree as ET

assets = Path(__file__).resolve().parent
source = Path(sys.argv[1]).resolve()
data = source / 'data'
ext = assets.parent / 'extension'
version = json.loads((ext / 'package.json').read_text())['version']

def edit(file, old, new, count=1):
    path = source / file
    original = path.read_text('utf-8')
    if original.count(old) != count:
        raise RuntimeError(f"Source layout changed in {file}. Use v1.3.18.7 or review the patch.")
    path.write_text(original.replace(old, new), encoding='utf-8')

# Window metadata keeps both version numbers. The CLI still reports the source tag.
for file in ('src/app/app.cpp', 'src/app/commands/cmd_about.cpp'):
    edit(file, 'fmt::format("{} v{}", get_app_name(), get_app_version())',
         'fmt::format("{} v{}  |  Shadow Edition '+version+'", get_app_name(), get_app_version())')
edit('src/app/app.cpp','  initialize_color_spaces(pref);',
'''  // Respect a previously selected theme.
  if (isGui() && !get_config_string("theme", "selected", "")[0] &&
      !get_config_bool("shadow", "initialized", false)) {
    pref.theme.selected("shadow-violet");
    set_config_bool("shadow", "initialized", true);
  }
  initialize_color_spaces(pref);''')
edit('src/app/app.cpp','  extensions().executeInitActions();',
'''  extensions().executeInitActions();
  // Plugin commands become available after the normal shortcut import.
  if (isGui() && Commands::instance()->byId("ShadowSearch")) {
    auto* keys = KeyboardShortcuts::instance();
    const ui::Shortcut chord("Ctrl+Shift+P");
    bool taken = false;
    for (const auto& key : *keys) {
      if (key->hasShortcut(chord)) {
        taken = true;
        break;
      }
    }
    auto search = keys->command("ShadowSearch");
    if (!taken && search && search->shortcuts().empty())
      search->add(chord, KeySource::ExtensionDefined, *keys);
  }''')
edit('data/pref.xml','    <section id="general">\n      <option id="language"',
'''    <section id="general">
      <option id="shadow_dock" type="bool" default="true" />
      <option id="language"''')
edit('src/app/ui/main_window.h','  Dock* m_customizableDock;',
     '  Dock* m_customizableDock;\n  std::unique_ptr<Widget> m_shadowBar;')
main = 'src/app/ui/main_window.cpp'
edit(main, '#include "ui/app_state.h"', '''#include "ui/app_state.h"
#include "ui/box.h"
#include "ui/button.h"''')
edit(main, '  m_dock->dock(ui::CENTER, m_customizableDockPlaceholder.get());',
'''  m_dock->dock(ui::CENTER, m_customizableDockPlaceholder.get());
  m_shadowBar = std::make_unique<ui::HBox>();
  m_shadowBar->setId("shadow-tools");
  auto addShadowButton = [this](const char* label, const char* id) {
    auto* button = new ui::Button(label);
    button->Click.connect([id] {
      if (auto* cmd = Commands::instance()->byId(id))
        UIContext::instance()->executeCommandFromMenuOrShortcut(cmd);
    });
    m_shadowBar->addChild(button);
  };
  addShadowButton("Float", "ShadowPanel");
  addShadowButton("Find", "ShadowSearch");
  addShadowButton("Outline", "ShadowOutline");
  addShadowButton("Shade", "ShadowShade");
  addShadowButton("Tiles", "ShadowTiles");
  addShadowButton("Rig", "ShadowRig");
  addShadowButton("Play", "ShadowWalk");
  addShadowButton("Godot", "ShadowGodot");
  addShadowButton("Recent", "ShadowRecent");
  addShadowButton("Setup", "ShadowSettings");
  m_dock->dock(ui::BOTTOM, m_shadowBar.get());''')
edit(main, '  pref.general.showMenuBar.AfterChange.connect([this] { configureWorkspaceLayout(); });',
'''  pref.general.showMenuBar.AfterChange.connect([this] { configureWorkspaceLayout(); });
  m_shadowBar->setVisible(pref.general.shadowDock());
  pref.general.shadowDock.AfterChange.connect([this] { configureWorkspaceLayout(); });''')
edit(main,'  m_statusBar->setVisible(normal);',
     '  m_statusBar->setVisible(normal);\n  m_shadowBar->setVisible(normal && pref.general.shadowDock());')

# Pixel-rounded highlight corners. Inactive rows and menu hit areas stay unchanged.
edit('src/app/ui/skin/skin_theme.cpp',
     '  g->fillRect(bg, bounds);\n\n  // Draw an indicator for selected items',
'''  if (bg != colors.menuitemNormalFace() && bounds.w > 6*scale && bounds.h > 6*scale) {
    g->fillRect(colors.menuitemNormalFace(), bounds);
    g->fillRect(bg, gfx::Rect(bounds.x+2*scale, bounds.y, bounds.w-4*scale, bounds.h));
    g->fillRect(bg, gfx::Rect(bounds.x+scale, bounds.y+scale, bounds.w-2*scale, bounds.h-2*scale));
    g->fillRect(bg, gfx::Rect(bounds.x, bounds.y+2*scale, bounds.w, bounds.h-4*scale));
  }
  else {
    g->fillRect(bg, bounds);
  }

  // Draw an indicator for selected items''')
tabs = 'src/app/ui/tabs.cpp'
edit(tabs, 'animationTime()', 'shadowEase(animationTime())',3)
edit(tabs, 'WidgetType Tabs::Type()', '''static double shadowEase(double t)
{
  return t*t*(3.0-2.0*t);
}

WidgetType Tabs::Type()''')
edit(tabs,'ANI_ADDING_TAB_TICKS   5','ANI_ADDING_TAB_TICKS   8')
edit(tabs,'ANI_REORDER_TABS_TICKS 5','ANI_REORDER_TABS_TICKS 8')

# Make selectable local variants. Preserve the original dark theme, authors and license.
root = data / 'extensions'
base = root / 'aseprite-theme'
package = json.loads((base / 'package.json').read_text(encoding='utf-8'))
package.update(name='shadow-theme', displayName='Shadow Night',
               description='Shadow color variants adapted from Aseprite Default Dark by its credited authors. CC BY 4.0.')
choices=[]
for name, accent in {'Violet':'#bc9bff','Mint':'#67eabb','Ember':'#ff9d77','Ice':'#7acfff'}.items():
    dst = root / 'shadow-theme' / name.lower()
    shutil.copytree(base/'dark', dst)
    if not (dst/'sheet.png').exists():
        raise RuntimeError('Missing dark theme sprite sheet')
    tree=ET.parse(dst/'theme.xml')
    tree.getroot().set('name','Shadow '+name)
    mapping={'#2c2c30':'#242333','#333333':'#292839','#41444a':'#333248',
             '#202125':'#191925','#c0c0c0':'#e1dff2','#575b61':'#494660',
             '#e1b85f':accent,'#6e9adb':accent}
    custom={k:accent for k in ('selected','menuitem_highlight_face','link_text',
             'workspace_link','tab_active_text','timeline_band_highlight','window_titlebar_text')}
    custom.update(menuitem_highlight_text='#161524',menuitem_hot_text=accent,menuitem_hot_face='#37334e',
                  selected_text='#181625',listitem_selected_text='#181625',filelist_selected_row_text='#181625',
                  workspace='#1a1927',editor_face='#191821',timeline_active_text='#161524')
    for item in tree.findall('./colors/color'):
        val=item.get('value','')
        item.set('value',custom.get(item.get('id'),mapping.get(val.lower(),val)))
    tree.write(dst/'theme.xml',encoding='utf-8',xml_declaration=True)
    choices.append({'path':'./'+name.lower(),'id':'shadow-'+name.lower(),'variant':name})
package['contributes']={'themes':choices}
(root/'shadow-theme/package.json').write_text(json.dumps(package,indent=2),encoding='utf-8')
(root/'shadow-theme/ATTRIBUTION.txt').write_text(
    'Color variants of Aseprite Default Dark. Original authors and contributors are listed in package.json and theme.xml.\n'
    'Source https://github.com/aseprite/aseprite/tree/main/data/extensions/aseprite-theme\n'
    'CC BY 4.0 https://creativecommons.org/licenses/by/4.0/\n',encoding='utf-8')

# Windows icon container with four PNG frames plus the Linux window icons.
icons = data/'icons'
frames=[]
for size in (16,32,64,128):
    path=assets/f'ase{size}.png'
    blob=path.read_bytes()
    assert blob.startswith(b'\x89PNG') and struct.unpack('>II',blob[16:24])==(size,size)
    frames.append((size,blob))
    shutil.copy2(path,icons/path.name)
offset=6+16*len(frames)
ico=struct.pack('<HHH',0,1,len(frames))
for n,blob in frames:
    ico+=struct.pack('<BBBBHHII',n,n,0,0,1,32,len(blob),offset)
    offset+=len(blob)
(icons/'ase.ico').write_bytes(ico+b''.join(blob for _,blob in frames))
dest=root/'shadow-pixel-tools'
dest.mkdir()
for file in ['package.json','logo.png','shadow.lua']:
    shutil.copy2(ext/file,dest/file)
print('Prepared Aseprite with Shadow Edition',version)

