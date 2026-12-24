"""Pre-render the original campus geometry as transparent, compact static layers.
Clouds, birds, and windmills remain native animated Flutter paths. No photo is
used as a replacement for the campus; all original spatial geometry is retained.
"""
from pathlib import Path
from tempfile import TemporaryDirectory
from PIL import Image
import subprocess, os
from generate_campus_svg import create, PHASES, OUT

target = OUT / 'layers'
target.mkdir(exist_ok=True)
with TemporaryDirectory() as tmp:
    tmp = Path(tmp)
    env = dict(os.environ, XDG_CONFIG_HOME=str(tmp/'config'), XDG_CACHE_HOME=str(tmp/'cache'))
    for phase in PHASES:
        for dark in (False, True):
            name = phase + ('-dark' if dark else '')
            for label, svg in zip(('terrain','campus'), create(phase,dark,split=True)):
                src = tmp / 'layer.svg'; png = tmp / 'layer.png'
                src.write_text(svg)
                subprocess.run(['inkscape',str(src),'--export-type=png','--export-width=900','--export-background-opacity=0','--export-filename='+str(png)],check=True,env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
                image=Image.open(png).convert('RGBA')
                out=target/f'{name}-{label}.webp'
                image.save(out,'WEBP',quality=77,method=6,alpha_quality=100)
                print(out.name, out.stat().st_size)
