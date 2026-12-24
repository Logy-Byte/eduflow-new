"""Original vector geometries traced from the campus reference plane.
Uses only the standard library. No raster, filters, network fonts or external SVG links.
"""
from pathlib import Path
import math, random, xml.etree.ElementTree as ET
OUT=Path(__file__).resolve().parents[1]/'assets/illustrations/campus'
OUT.mkdir(parents=True,exist_ok=True)
PHASES=['morning','afternoon','evening','night']
def create(phase,dark,split=False):
    shade=0.46 if phase=='night' else .30 if dark else 0
    def col(h,amt=shade):
        h=h.strip('#'); c=[int(h[i:i+2],16) for i in range(0,6,2)]
        return '#'+''.join(f'{round(v*(1-amt)+d*amt):02x}' for v,d in zip(c,(24,44,64)))
    def xy(p):return f'{p[0]:.2f} {p[1]:.2f}'
    def poly(pts,fill,stroke=None,sw=.7):
        return f'<polygon points="{" ".join(xy(p) for p in pts)}" fill="{fill}"'+(f' stroke="{stroke}" stroke-width="{sw}"' if stroke else '')+'/>'
    def path(d,fill,stroke=None,sw=1):
        return f'<path d="{d}" fill="{fill}"'+(f' stroke="{stroke}" stroke-width="{sw}" stroke-linecap="round" stroke-linejoin="round"' if stroke else '')+'/>'
    def ell(x,y,rx,ry,fill,op=1):
        return f'<ellipse cx="{x:.2f}" cy="{y:.2f}" rx="{rx:.2f}" ry="{ry:.2f}" fill="{fill}" opacity="{op:.2f}"/>'
    def line(a,b,stroke,sw=1):
        return path(f'M{xy(a)} L{xy(b)}','none',stroke,sw)
    def grad(name,colors,radial=False):
        tag='radialGradient' if radial else 'linearGradient'
        attrs='cx="35%" cy="24%" r="75%"' if radial else 'x1="0" y1="0" x2="1" y2="1"'
        return f'<{tag} id="{name}" {attrs}>'+''.join(f'<stop offset="{i/(len(colors)-1):.3f}" stop-color="{c}"/>' for i,c in enumerate(colors))+f'</{tag}>'
    def g(name):return 'url(#'+name+')'
    defs=[]
    for name,colors,radial in [
        ('far',['#d0dcc7','#9bb5a0'],False),('hill',['#b8d18a','#629766','#487a59'],False),('woods',['#84ad69','#447b52'],False),
        ('grass',['#d3df91','#a5c966','#64944c'],False),('asphalt',['#9a9a99','#647b91','#485d78'],False),
        ('cream',['#fff0d5','#e0c8a4','#c4aa88'],False),('side',['#ddbb95','#a78970','#d8b18d'],False),
        ('brick',['#d38d63','#b36343','#874832'],False),('glass',['#a8c5d1','#557f94','#223e50','#172e3b'],False),
        ('lit',['#fbdfaa','#ab8053','#68594a'],False),('leaf',['#91b94a','#477936','#193d28'],True),
        ('leafWarm',['#e2dc82','#91b34f','#31552e'],True),('shadow',['#6b8057','#51634c'],False),
        ('brown',['#c9985c','#876039','#4d3929'],False),('canopy',['#fff3da','#ddc4a3','#a28a70'],False),
        ('recess',['#9b876f','#d6bd9e','#efe0c8'],False),('hillLight',['#e0dca3','#9eb96e','#5c925c'],False),
        ('hillShadow',['#648b64','#3d7151'],False),('roadSheen',['#b4aaa0','#70839a','#51657d'],False),
        ('leafShade',['#678f3a','#315e31','#19392b'],True),('goldFlower',['#f1e9a4','#d8b762'],True)
    ]:defs.append(grad(name,[col(c) for c in colors],radial))
    # Organic foliage: 3 distinct lobe silhouettes and compound small leaf
    # accents using a handful of paths per reusable symbol, never per-leaf widgets.
    outlines=[
      'M-15 2 Q-23 -3 -17 -12 Q-21 -20 -9 -22 Q-4 -29 5 -24 Q11 -29 15 -19 Q23 -18 20 -10 Q27 -6 20 2 Q23 12 12 12 Q7 21 -3 16 Q-12 21 -16 12 Q-24 10 -15 2Z',
      'M-17 3 Q-24 -8 -15 -13 Q-20 -22 -8 -22 Q-5 -29 3 -25 Q9 -30 16 -18 Q23 -22 24 -11 Q29 -4 20 2 Q25 11 13 15 Q8 21 -2 16 Q-15 23 -19 11Z',
      'M-21 0 Q-27 -9 -16 -15 Q-13 -25 -4 -22 Q3 -29 12 -23 Q20 -26 22 -14 Q29 -9 21 -3 Q27 7 16 12 Q13 19 3 17 Q-6 24 -11 16 Q-23 15 -21 0Z']
    rng=random.Random(7)
    def leaf_detail(seed,tone):
        r=random.Random(seed); chunks=[]
        for i in range(4):
            angle=r.uniform(0,math.tau); radius=r.uniform(3,13)
            x=math.cos(angle)*radius;y=math.sin(angle)*radius-5
            w=r.uniform(1.6,3.6);h=r.uniform(1.0,2.5)
            chunks.append(f'M{x-w:.2f} {y:.2f} L{x:.2f} {y-h:.2f} L{x+w:.2f} {y:.2f} L{x:.2f} {y+h:.2f}Z')
        return path(' '.join(chunks),col(tone))
    # Distance woodland uses only 2 simple paths; detailed trees/gardens use
    # the differentiated silhouettes and highlight/shadow compound details.
    defs.append('<g id="cluster">'+path(outlines[0],g('leaf'))+path('M-12 -10 Q-6 -18 1 -17 Q-6 -6 -12 -2Z',col('a9bd61'))+'</g>')
    for i,outline in enumerate(outlines):
        symbol=path(outline,g('leafShade' if i==2 else 'leaf'))
        symbol+=leaf_detail(73+i,'355d31')+leaf_detail(35+i,'b2c662')
        defs.append(f'<g id="leafCluster{i}">{symbol}</g>')
        defs.append(f'<g id="bush{i}">'+path(outline,g('leafWarm' if i==1 else 'leaf'))+path('M-12 -10 Q-6 -18 1 -17 Q-6 -6 -12 -2Z',col('a9bd61'))+'</g>')
    tree=[ell(23,1,45,8,col('314c39'),.24),path('M-4 0 Q0 -26 -2 -63 L1 -64 Q4 -23 5 0 L2 2Z',g('brown')),
        path('M-2 -2 Q1 -22 0 -40','none',col('b08c5f'),.6)]
    for a,bp in [((0,-18),(-14,-48)),((1,-24),(17,-62)),((1,-38),(-9,-72)),((0,-44),(15,-82))]:tree.append(line(a,bp,col('725239'),1.8))
    for i,(x,y,sc) in enumerate([(-22,-42,.98),(-19,-61,.9),(-7,-75,.95),(2,-92,.64),(17,-73,.93),(26,-49,.92),(9,-48,1.05),(-6,-39,.91),(3,-26,.57),(-28,-52,.52),(18,-58,.62),(-11,-82,.57)]):
        tree.append(f'<use href="#leafCluster{i%3}" transform="translate({x} {y}) scale({sc*(.92+rng.random()*.18):.2f}) rotate({rng.randrange(-22,23)})"/>')
    defs.append('<g id="tree">'+''.join(tree)+'</g>')
    # Recessed flower bed: irregular low foliage, compound petals and dark soil.
    hedge=[ell(24,2,30,6,col('304b2d'),.35)]
    for i in range(6):
        hedge.append(f'<use href="#bush{i%3}" transform="translate({i*9} {math.sin(i*1.8)*2:.1f}) scale({.31+.04*(i%3):.2f}) rotate({(-1)**i*8})"/>')
    flower=path('M2 -4q2 -4 4 0q-2 3 -4 0Z M16 -5q2 -4 4 0q-2 3 -4 0Z M29 -4q2 -4 4 0q-2 3 -4 0Z M43 -6q2 -4 4 0q-2 3 -4 0Z',g('goldFlower'))
    defs.append('<g id="hedge">'+''.join(hedge)+flower+'</g>')
    # normalized scene viewBox; preserve its corrected physical ratio in Flutter.
    b=[]
    def use(name,x,y,scale=1):return f'<use href="#{name}" transform="translate({x} {y}) scale({scale})"/>'
    # Sun/moon is circular in the physical 1000×493 plane, corrected y radius.
    sun={'morning':(869,108,'ffd48e'),'afternoon':(871,86,'ffe267'),'evening':(850,119,'ffb16f'),'night':(871,91,'e5eadf')}[phase]
    b.append(ell(sun[0],sun[1],54,48,col(sun[2],.03),.16))
    b.append(ell(sun[0],sun[1],32,28.6,col(sun[2],.02)))
    if phase=='night':
        b.append(ell(sun[0]+10,sun[1]-6,29,25.9,'#243e58'))
        for x,y in [(360,52),(420,76),(509,37),(577,54),(646,35),(713,22),(773,68),(958,51),(930,22),(682,102),(835,22)]:
            b.append(ell(x,y,.8,.72,'#e3e8f9',.8))
    # Actual silhouette trace. No hard sky rectangle.
    b.append(path('M0 246 C180 223 340 201 425 186 S526 147 560 147 S676 157 730 135 S864 103 893 105 S982 124 1000 128 V329 H0Z',g('far')))
    b.append(path('M0 272 C195 250 315 221 400 178 S513 151 554 151 S597 166 616 169 S707 123 735 123 S798 143 802 135 S901 162 914 173 S977 170 1000 165 V330 H0Z',g('hill')))
    b.append(path('M0 287 C169 262 307 257 410 226 S488 180 490 180 S545 167 557 176 S601 206 612 210 S695 159 726 160 S838 210 916 198 S980 186 1000 193 V330 H0Z',g('woods')))
    # Broad sunlit ridges instead of unbounded stippling.
    for d in ['M425 229 Q481 177 557 176 Q570 180 597 202 Q548 192 516 207 Q464 220 425 229Z',
              'M621 210 Q696 148 735 123 Q763 122 796 139 Q752 143 716 175 Q677 201 621 210Z',
              'M795 145 Q850 157 914 173 Q943 181 975 170 Q932 201 871 183 Q827 171 795 145Z',
              'M493 247 Q537 207 592 219 Q617 230 663 220 Q602 251 542 240Z']:
        b.append(path(d,g('hillLight'),None))
    # Shaped valley shadow bands preserve contour continuity rather than dots.
    for d in [
      'M400 237 C454 215 469 182 513 179 Q485 204 470 225 Q441 235 400 237Z',
      'M558 181 C586 188 613 209 631 209 Q610 223 582 215 Q571 198 558 181Z',
      'M734 133 C736 149 718 181 700 198 Q746 181 769 163 Q768 143 734 133Z',
      'M803 161 Q845 170 873 186 Q903 200 941 200 Q903 215 861 202 Q829 189 803 161Z',
      'M635 245 Q693 212 744 212 Q770 217 786 229 Q725 220 685 243Z']:
        b.append(path(d,g('hillShadow')))
    # Forest contours: 20 larger textured clusters, arranged along crest/valley.
    for x,y,sc in [(466,221,.46),(490,216,.48),(512,211,.48),(533,209,.53),(555,214,.46),(590,228,.43),(615,235,.41),(637,227,.48),(661,212,.5),(685,201,.5),(708,193,.5),(731,192,.48),(754,200,.45),(780,214,.42),(811,224,.49),(842,222,.41),(873,221,.46),(902,214,.42),(936,220,.48)]:
        b.append(use('cluster',x,y,sc))
    b.append(path('M0 300 Q245 287 480 300 Q758 290 1000 303 V440 H0Z',g('grass')))
    b.append(path('M423 334 C560 332 803 329 1000 359 L1000 440 199 440 C350 415 570 390 618 382 C653 372 609 356 423 347Z',col('d2bfa4')))
    b.append(path('M430 336 C563 334 804 333 1000 363 L1000 440 224 440 C373 416 576 393 625 384 C665 368 614 357 430 344Z',g('asphalt')))
    b.append(path('M458 339 C624 334 802 337 957 361 Q853 352 746 353 Q586 346 458 339Z',g('roadSheen')))
    b.append(path('M224 440 C373 416 576 393 625 384 Q640 379 645 372 Q639 385 590 399 L280 440Z',col('485b70')))
    b.append(path('M443 348 C553 350 628 359 633 372 Q622 360 537 353Z',col('baa38d')))
    b.append(path('M432 347 C615 359 654 371 618 382 C570 390 350 415 199 440','none',col('f4dfba'),2.4))
    b.append(path('M515 333 C790 331 946 344 1000 366','none',col('eddbb9'),2))
    b.append(path('M585 340 C756 339 915 353 994 375','none',col('c9ad70'),.8))
    terrain_cut = len(b)
    # Architecture: exact R10 projection planes, cream facades and central brick.
    def proj(p,u,v):
        return tuple((1-v)*((1-u)*p[0][i]+u*p[1][i])+v*((1-u)*p[3][i]+u*p[2][i]) for i in range(2))
    def q(p,u,v,w,h):return [proj(p,u,v),proj(p,u+w,v),proj(p,u+w,v+h),proj(p,u,v+h)]
    def window(p,u,v,w,h,lit=False):
        # Deep reveal and bevels; all boundaries lie on the original wall plane.
        b.append(poly(q(p,u-.009,v-.016,w+.018,h+.03),g('recess')))
        b.append(poly(q(p,u,v,w,h),col('142c36')))
        b.append(poly(q(p,u+w*.065,v+h*.07,w*.87,h*.85),g('lit' if lit else 'glass')))
        # A narrow sky reflection and darker lower interior; no mirrored sticker.
        if not lit:
            b.append(poly([proj(p,u+w*.08,v+h*.10),proj(p,u+w*.48,v+h*.10),proj(p,u+w*.23,v+h*.53),proj(p,u+w*.08,v+h*.53)],col('a0bec9')))
            b.append(poly(q(p,u+w*.54,v+h*.65,w*.34,h*.24),col('29424d')))
        for m in [.49]:b.append(line(proj(p,u+w*m,v),proj(p,u+w*m,v+h),col('213943'),1.65))
        for m in [.34]:b.append(line(proj(p,u,v+h*m),proj(p,u+w,v+h*m),col('213943'),1.3))
        b.append(line(proj(p,u,v),proj(p,u+w,v),col('122834'),1.2))
        b.append(line(proj(p,u,v),proj(p,u,v+h),col('899b9a'),.65))
        b.append(poly(q(p,u-.008,v+h,w+.016,.027),g('canopy')))
        b.append(line(proj(p,u-.008,v+h+.027),proj(p,u+w+.008,v+h+.027),col('877767'),.7))
    b.append(use('tree',36,335,.68));b.append(use('tree',528,279,.8))
    annex=[(387,239),(478,236),(478,321),(389,323)]
    front=[(475,208),(897,186),(897,322),(475,321)]
    side=[(897,186),(946,204),(946,317),(897,322)]
    b.append(ell(706,323,256,15,col('435749'),.25))
    b.append(poly(annex,g('cream')))
    for v in [.18,.64]:window(annex,.19,v,.32,.23,phase=='night')
    b.append(poly(side,g('side')));b.append(poly(front,g('cream')))
    for p in [front,side]:
        for v in [.11,.59]:b.append(poly(q(p,.02,v,.96,.28),g('recess')))
        for v in [0,.45,.89]:
            b.append(poly(q(p,0,v,1,.11 if v==.89 else .09),g('canopy')))
            b.append(line(proj(p,0,v+.09),proj(p,1,v+.09),col('9e8d74'),1.2))
            b.append(line(proj(p,0,v+.014),proj(p,1,v+.014),col('fff2d8'),.65))
        b.append(poly(q(p,0,.94,1,.06),col('7a7769')))
    for u in [.12,.23,.60,.76,.88]:
        b.append(poly(q(front,u-.013,.09,.027,.34),g('canopy')))
        b.append(poly(q(front,u-.013,.55,.027,.34),g('canopy')))
    for i,u in enumerate([.035,.125,.215,.645,.76,.875]):
        for v in [.13,.60]:window(front,u,v,.074,.285,phase=='night' and (i%3!=0))
    for u in [.15,.56]:
        for v in [.15,.61]:window(side,u,v,.30,.27,phase=='night')
    b.append(poly([(474,204),(896,182),(950,200),(946,207),(897,188),(474,211)],g('canopy')))
    b.append(line((475,213),(897,191),col('97836c'),1.5))
    tower=[(590,183),(731,175),(731,321),(590,322)]
    ts=[(731,175),(765,190),(765,319),(731,321)]
    b.append(poly(tower,g('brick')));b.append(poly(ts,g('brick')))
    # Bricks deliberately limited to 18 horizontal strokes, 32 stair-staggered joints.
    for r in range(1,19):
        v=r/19;b.append(line(proj(tower,0,v),proj(tower,1,v),col('e8a987'),.43))
        for k in [2,5,8]:
            u=(k-(.5 if r%2 else 0))/10
            b.append(line(proj(tower,u,v),proj(tower,u,min(1,v+1/19)),col('a55f48'),.38))
    b.append(poly([(588,179),(732,171),(768,186),(765,191),(731,179),(589,186)],g('canopy')))
    lobby=[(604,261),(715,258),(715,319),(604,321)]
    b.append(poly(lobby,g('lit' if phase=='night' else 'glass')))
    for u in [0,.18,.36,.55,.72,1]:b.append(line(proj(lobby,u,0),proj(lobby,u,1),col('203339'),2))
    b.append(line(proj(lobby,0,.32),proj(lobby,1,.32),col('263a41'),2))
    for u in [.46,.57]:b.append(line(proj(lobby,u,.57),proj(lobby,u,.74),col('dcd7c3'),1.2))
    b.append(poly(q(lobby,0,0,1,.11),col('273a3e')))
    for x in [589,708]:
        b.append(poly([(x,259),(x+10,259),(x+10,319),(x,320)],g('canopy')))
        b.append(poly([(x+10,259),(x+14,262),(x+14,318),(x+10,319)],col('967d60')))
    b.append(poly([(574,251),(717,247),(739,258),(594,263)],g('canopy')))
    b.append(poly([(574,251),(717,247),(717,258),(574,263)],g('canopy')))
    b.append(poly([(717,247),(739,258),(739,267),(717,258)],col('a58b72')))
    b.append(poly([(594,263),(739,258),(739,267),(594,270)],col('948169')))
    for i in range(5):
        b.append(poly([(596-i*3,320+i*2.2),(714+i*3,319+i*2.2),(718+i*3,321+i*2.2),(592-i*3,322+i*2.2)],g('canopy')))
    # Dense clipped garden beds and real bench slats; foreground leaves frame edges.
    for x,y,sc in [(464,326,.8),(511,325,.8),(743,328,.82),(788,329,.82),(834,329,.82),(880,328,.82),(927,328,.64),
                    (190,420,1.02),(243,412,1.07),(295,404,1.12),(350,398,1.08),(404,390,1.02),(458,383,1.04),(506,371,1.03),(552,367,.9)]:
        b.append(use('hedge',x,y,sc))
    b.append(use('tree',451,365,1.53));b.append(use('tree',981,340,1.62))
    # Bench frame, legs, individual wood seat/back slats and grounded shadow.
    b.append('<g transform="translate(370 376) scale(1.58)">')
    b.append(ell(16,1,23,4,col('364633'),.31))
    for dx in [0,27]:
        b.append(line((dx,0),(dx,-18),col('3e4940'),1.9));b.append(line((dx+5,0),(dx+5,-9),col('3e4940'),1.9))
    for i in range(3):
        y=-18+i*3.2
        b.append(poly([(-4,y),(31,y),(31,y+2.4),(-4,y+2.4)],g('brown')))
        b.append(line((-4,y),(31,y),col('d2aa72'),.45))
    b.append(poly([(-5,-9),(31,-9),(35,-6),(0,-6)],g('brown')))
    b.append(line((0,-6),(35,-6),col('ce9c62'),1.2));b.append('</g>')
    b.append('<g transform="translate(963 360) scale(1.95)">')
    b.append(ell(1,0,6,2,col('637269'),.8));b.append(line((0,0),(0,-57),col('39484b'),2.3))
    b.append(line((0,-57),(9,-58),col('39484b'),2.1));b.append(poly([(6,-61),(14,-61),(13,-55),(5,-55)],col('465358')))
    b.append(ell(9,-58,5,2.4,'#f7e6a8',.95))
    if phase=='night':b.append(ell(9,-58,13,12,'#ffdf93',.16))
    b.append('</g>')
    # cropped edge leaf clusters, never positioned above the greeting.
    for i,(x,y,sc) in enumerate([(10,441,1.4),(43,447,1.8),(89,451,1.5),(915,449,1.5),(955,449,1.8),(995,443,1.8)]):
        b.append(use(f'leafCluster{i%3}',x,y,sc))
    def render(items):
        svg='<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="1000" height="493" viewBox="0 0 1000 493"><defs>'+''.join(defs)+'</defs><g transform="scale(1 1.120454545)">'+''.join(items)+'</g></svg>'
        svg=svg.replace(' href="#',' xlink:href="#')
        ET.fromstring(svg)
        return svg
    return (render(b[:terrain_cut]), render(b[terrain_cut:])) if split else render(b)

if __name__ == '__main__':
    for phase in PHASES:
        for dark in (False,True):
            name=f'{phase}{"-dark" if dark else ""}.svg'
            (OUT/name).write_text(create(phase,dark),encoding='utf-8')
            print(name,(OUT/name).stat().st_size)
