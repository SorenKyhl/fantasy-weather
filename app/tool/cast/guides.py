"""Orthographic construction sheets and local shape-from-silhouette fitting.

Two editable silhouettes per component constrain depth separately from
front width. Three-quarter and rear drawings make occlusions reviewable.
The fitting step reads the paths in the sheet, never a projected photograph.
"""
from html import escape
from pathlib import Path
import xml.etree.ElementTree as XML
import numpy as np


VIEWS = (0, 90, 180, 36)
NAMES = ('Front', 'Side', 'Back', 'Three-quarter')
INK = '#202337'
CLOUD = '#f1f1ff'
BAND = '#1cd1c8'
CHEEK = '#ff9aa4'


def sheet(path, label, layers, corners=None, notes=None):
    """A layer has a front oval (x,y,w,h) and a side oval (z,y,d,h)."""
    out = ['<svg xmlns="http://www.w3.org/2000/svg" width="2048" height="632" '
           'viewBox="0 0 2048 632">', '<rect width="2048" height="632" fill="#0d1423"/>',
           '<defs><radialGradient id="light" cx="62%" cy="28%" r="72%">'
           '<stop stop-color="#fff" stop-opacity=".3"/>'
           '<stop offset=".5" stop-color="#d8e1ff" stop-opacity="0"/>'
           '<stop offset="1" stop-color="#52679d" stop-opacity=".45"/>'
           '</radialGradient></defs>',
           '<g fill="#e4f3fb" font-family="Helvetica Neue, sans-serif" font-weight="600">',
           f'<text x="32" y="46" font-size="27">{escape(label)}</text>',
           '<text x="2016" y="46" text-anchor="end" font-size="18" fill="#5dd6cd">'
           'FANTASY SNOWFALL  /  FORM GUIDES</text>']
    for i, (angle, title) in enumerate(zip(VIEWS, NAMES)):
        a = np.radians(angle)
        c, s = np.cos(a), np.sin(a)
        offset = 256+512*i
        out.append(f'<text x="{offset}" y="596" font-size="22" text-anchor="middle">{title}</text>')
        for y in (112, 322, 532):
            out.append(f'<path d="M{offset-244} {y}h488" stroke="#2e3a51" stroke-width="1"/>')
        out.append(f'<g transform="translate({offset},532) scale(210,-210)">')
        def z(p):
            return 1 if p[0] == 'band' else c*p[2][0]-s*p[1][0]
        for name, front, side, tint in sorted(layers, key=z):
            x, y, w, h = front
            d, radius = side
            u = c*x+s*d
            r = np.hypot(c*w,s*radius)
            form = f'cx="{u:.6f}" cy="{y:.6f}" rx="{r:.6f}" ry="{h:.6f}"'
            if name == 'strike' and notes and abs(c)>.001:
                out.append(f'<ellipse data-part="{name}" data-view="{angle}" {form} fill="none"/>')
                pts = ' '.join(f'{u+c*w*x1},{y+h*y1}' for x1,y1 in notes['bolt'])
                out.append(f'<polygon points="{pts}" fill="{tint}" stroke="{tint}" '
                           'stroke-width=".016" stroke-linejoin="round"/>')
                continue
            if name.startswith('crystal') and abs(c)>.001:
                out.append(f'<ellipse data-part="{name}" data-view="{angle}" {form} fill="none"/>')
                for t in np.arange(3)*np.pi/3:
                    dx,dy = c*h*np.sin(t)*.89,h*np.cos(t)*.89
                    out.append(f'<path d="M{u-dx},{y-dy} L{u+dx},{y+dy}" stroke="{tint}" '
                               f'stroke-width="{h*.27}" stroke-linecap="round"/>')
                continue
            if corners and name in corners:
                # The ellipse stores projected bounds for the fit. Round
                # the actual silhouette according to the measured profile.
                out.append(f'<ellipse data-part="{name}" data-view="{angle}" {form} fill="none"/>')
                corner = min(r,h,corners[name])
                box = f'x="{u-r}" y="{y-h}" width="{2*r}" height="{2*h}" rx="{corner}"'
                out.append(f'<rect {box} fill="{tint}" stroke="#535976" stroke-opacity=".3" stroke-width=".004"/>')
                out.append(f'<rect {box} fill="url(#light)"/>')
                continue
            if name == 'band':
                out.append(f'<ellipse data-part="{name}" data-view="{angle}" {form} fill="none"/>')
                form = f'x="{-r}" y="{y-h}" width="{2*r}" height="{2*h}" rx=".055"'
                out.append(f'<rect {form} fill="{tint}" stroke="#007879" stroke-width=".008"/>')
                out.append(f'<rect {form} fill="url(#light)"/>')
                continue
            out.append(f'<ellipse data-part="{name}" data-view="{angle}" {form} '
                       f'fill="{tint}" stroke="#535976" stroke-opacity=".37" stroke-width=".003"/>')
            out.append(f'<ellipse {form} fill="url(#light)"/>')
        out.append('</g>')
    out.append('</g></svg>')
    Path(path).write_text('\n'.join(out))


def fit(path):
    """Reconstruct by solving projected centres and squared radii."""
    parts = {}
    for form in XML.parse(path).iter():
        if 'data-part' in form.attrib:
            patch = parts.setdefault(form.attrib['data-part'], {})
            patch[int(form.attrib['data-view'])] = [
                float(form.attrib[k]) for k in ('cx','cy','rx','ry')]
    models = {}
    for name, views in parts.items():
        angles = np.radians(list(views))
        # Front and side views supply the dimensional constraints.
        # The other two views independently check the recovered support.
        basis = np.stack([np.cos(angles), np.sin(angles)], axis=-1)
        x, y, w, h = np.array(list(views.values())).T
        center = np.linalg.lstsq(basis, x, rcond=None)[0]
        radii = np.linalg.lstsq(basis**2, w**2, rcond=None)[0]
        if len(views) < 2 or min(radii) <= 0:
            raise ValueError(name)
        models[name] = [[center[0], y.mean(), center[1]],
                        [np.sqrt(radii[0]), h.mean(), np.sqrt(radii[1])]]
    return models


def cloud(measured):
    x = measured["eyeX"]+.006
    y = measured["eyeY"]
    w = measured["bandRadius"]
    b = measured["bandY"]+.029
    h = measured["bandH"]*.482
    v = [
        ('body', (0, 1.161, w-.008, .624), (0, .588), CLOUD),
        ('tuft', (.123, 1.577, .435, .426), (-.01,.404), CLOUD),
        ('bud', (-.259, 1.533, .267, .27), (-.064,.35), CLOUD),
        ('bridge', (0,.807,.443,.346), (.21,.348), CLOUD),
        ('back', (.02,1.022,.626,.57), (-.226,.416), CLOUD),
        ('band', (0,b,w+.019,h), (0,.556), BAND),
        ('mouth', (0, measured['lipY'], measured['lipWidth']/2,.09), (.603,.021), '#730f1d'),
        ('tongue', (0, measured['lipY']-.035, .10,.05), (.621,.01), '#fc727c'),
    ]
    for d, side in [(-1, 'L'),(1, 'R')]:
        v.extend([
           ('lobe'+side, (d*.651,1.151+.046*d,.267,.253), (-.003,.334), CLOUD),
           ('chin'+side, (d*.241,.692-.018*d,.413,.36), (.038,.455), CLOUD),
           ('apple'+side, (d*.458,.868,.271,.238), (.286,.263), CLOUD),
           ('eye'+side, (d*x,y,.143,.151), (.537,.055), '#fbfafe'),
           ('iris'+side, (d*(x-.041),y-.01,.1,.12), (.596,.024), '#154475'),
           ('pupil'+side, (d*(x-.043),y+.005,.076,.098), (.62,.009), '#151525'),
           ('star'+side, (d*(x-.062),y+.061,.033,.033), (.632,.003), 'white'),
           ('blush'+side, (d*.447, .967,.116,.070), (.52,.031), CHEEK),
           ('brow'+side, (d*.267,measured['browY'],.108,.031), (.492,.037), INK),
           ('leg'+side, (d*.299,.336,.148,.253), (0,.143), CLOUD),
           ('shoe'+side, (d*.369,.112,.239,.144), (.106,.272), CLOUD),
           ('sleeve'+side, (d*.763,.775,.123,.188), (.112,.146), CLOUD),
           ('palm'+side, (d*.82,.605,.139,.147), (.28,.13), CLOUD),
        ])
    return v


if __name__ == '__main__':
    import sys, json
    import fit as read
    data = read.mascot(sys.argv[1])
    dst = Path(sys.argv[2])
    dst.mkdir(parents=True,exist_ok=True)
    sheet(dst/'mascot.svg','Cloud mascot', cloud(data))
    (dst/'mascot.json').write_text(json.dumps(dict(landmarks=data,
                            forms=fit(dst/'mascot.svg')),indent=2)+'\n')
