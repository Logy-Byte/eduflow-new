"""Crop the rendered RGBA model and encode a compact transparent WebP.
Run from frontend_flutter: python tool/illustrations/prepare_school.py /tmp/eduflow-school.png
"""
from pathlib import Path
from PIL import Image
import sys
image=Image.open(sys.argv[1]).convert('RGBA')
left,top,right,bottom=image.getchannel('A').getbbox()
image=image.crop((max(0,left-10),max(0,top-10),min(image.width,right+10),min(image.height,bottom+10)))
image.thumbnail((500,450),Image.Resampling.LANCZOS)
output=Path('assets/illustrations/school-building.webp');output.parent.mkdir(parents=True,exist_ok=True)
image.save(output,'WEBP',quality=86,method=6,exact=True)
assert output.stat().st_size<100000
print(f'{image.width}×{image.height}, {output.stat().st_size:,} bytes; alpha {image.getchannel("A").getextrema()}')
