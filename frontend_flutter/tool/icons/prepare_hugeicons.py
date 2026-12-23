"""Extract the approved rounded free icons from the official 4.5.0 archive.
Keep MIT license and original geometry. No runtime SVG parsing or network.
Usage: python tool/icons/prepare_hugeicons.py /path/to/official/stroke_rounded.dart
"""
import ast,html,pathlib,re,sys
root=pathlib.Path(__file__).resolve().parents[2]
source=pathlib.Path(sys.argv[1]).read_text()
data=dict(re.findall(r'static const List<List<dynamic>> strokeRounded(\w+) = (\[.*?\n  \]);',source,re.S))
mapping=dict(l.split() for l in (root/'tool/icons/hugeicons_map.tsv').read_text().splitlines() if l.strip())
icons=sorted(set(x for f in (root/'lib').rglob('*.dart') if f.name!='eduflow_icon.dart' for x in re.findall(r'\bIcons\.(\w+)',f.read_text())))
def normalized(name):
 return re.sub(r'(_outlined|_outline|_rounded)$','',re.sub(r'(_outlined|_outline|_rounded)$','',name))
missing={x for x in icons if normalized(x) not in mapping}
assert not missing,missing
def body(name):
 out=[]
 for tag,attrs in ast.literal_eval(data[name]):
  assert tag in ('path','circle','ellipse')
  pairs=[]
  for k,v in attrs.items():
   if k=='key':continue
   k=re.sub(r'([A-Z])',lambda m:'-'+m.group(1).lower(),k)
   v=str(v).replace('currentColor','#141B34')
   pairs.append(f'{k}="{html.escape(v,quote=True)}"')
  out.append('<'+tag+' '+' '.join(pairs)+'/>')
 return '\n'.join(out)
target=root/'tool/icons/source'
target.mkdir(exist_ok=True)
chosen=set(mapping.values())|{'Student','UserGroup','Phone','Mail01','MaleSymbol','FemaleSymbol'}
for name in chosen:
 svg='<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none">\n'+body(name)+'\n</svg>'
 (target/(name+'.svg')).write_text(svg)
# Gender uses two original symbols combined in a new, consistent 24px layout.
(target/'GenderComposite.svg').write_text('<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none"><g transform="translate(0 7) scale(.67)">'+body('FemaleSymbol')+'</g><g transform="translate(8 0) scale(.67)">'+body('MaleSymbol')+'</g></svg>')
# Transparent semantic contact combinations. The two symbols are deliberately
# offset diagonally, with equal visual stroke weight and no opaque backing shape.
for role,person in {'Student':'Student','Parent':'UserGroup','Faculty':'Teaching'}.items():
 for kind,contact in {'Email':'Mail01','Phone':'Phone','Lock':'Lock'}.items():
  primary=body(person).replace('stroke-width="1.5"','stroke-width="1.9"')
  secondary=body(contact).replace('stroke-width="1.5"','stroke-width="2.5"')
  (target/(role+kind+'.svg')).write_text(
   '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none">'
   '<g transform="scale(.67)">'+primary+'</g>'
   '<g transform="translate(12 12) scale(.5)">'+secondary+'</g></svg>')
mapping['wc']='GenderComposite'
lines=['// Generated mapping: Hugeicons Free 4.5.0, MIT license.','import \'package:flutter/material.dart\';','final eduFlowGlyphs = <IconData, String>{']
for x in icons:lines.append(f"  Icons.{x}: '{mapping[normalized(x)]}',")
lines+=['};','']
(root/'lib/widgets/eduflow_icon_map.dart').write_text('\n'.join(lines))
print(f'{len(icons)} Material identifiers -> {len(chosen)+10} genuine source/composite glyphs (rounded free)')
