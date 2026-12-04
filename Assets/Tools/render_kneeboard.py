"""Render all eight dark kneeboards; optional Pillow, never installs.

The checklist SVG supports rect/line/text with explicit attributes; navigation
copy/layout comes from pages.json. Ordinary builds consume selected DDS/PNGs and
do not need Pillow or system fonts. Output must be a fresh external build folder.
"""
import argparse
import hashlib
import io
import json
import os
from pathlib import Path
import struct
import sys
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT/'Build'))
from assemble import safe_output
from build import output_root


def contrast_ratio(foreground, background):
    def luminance(color):
        channels = [int(color[i:i+2], 16)/255 for i in (1, 3, 5)]
        linear = [v/12.92 if v <= .04045 else ((v+.055)/1.055)**2.4 for v in channels]
        return sum(v*w for v, w in zip(linear, (.2126, .7152, .0722)))
    a, b = sorted((luminance(foreground), luminance(background)))
    return (b+.05)/(a+.05)


def catalogue():
    spec = json.loads((ROOT/'Assets/Source/Kneeboard/pages.json').read_text(encoding='utf-8'))
    if spec['schema'] != 1 or [p['number'] for p in spec['pages']] != list(range(1, 9)):
        raise ValueError('Expected eight ordered default kneeboards')
    names = [p['output'] for p in spec['pages']]
    if len(set(n.casefold() for n in names)) != 8 or any(Path(n).name != n for n in names):
        raise ValueError('Invalid/duplicate kneeboard output names')
    for ink in ('text', 'muted', 'accent', 'warning'):
        for background in ('background', 'surface', 'header'):
            if contrast_ratio(spec['theme'][ink], spec['theme'][background]) < 7:
                raise ValueError('Kneeboard text contrast below 7:1')
    return spec


def render(source, regular, bold):
    from PIL import Image, ImageDraw, ImageFont
    svg = ET.parse(source).getroot()
    size = tuple(int(svg.attrib[n]) for n in ('width', 'height'))
    image = Image.new('RGBA', size, 'white')
    draw = ImageDraw.Draw(image)
    fonts = {}
    for element in svg:
        tag = element.tag.rsplit('}', 1)[-1]
        a = element.attrib
        if tag == 'text':
            key = (a.get('font-weight') == 'bold', int(a['font-size']))
            if key not in fonts:
                fonts[key] = ImageFont.truetype(str(bold if key[0] else regular), key[1])
            anchor = {'start': 'ls', 'middle': 'ms', 'end': 'rs'}[a.get('text-anchor', 'start')]
            position = (float(a['x']), float(a['y']))
            text = ''.join(element.itertext())
            box = draw.textbbox(position, text, font=fonts[key], anchor=anchor)
            if box[0] < 0 or box[1] < 0 or box[2] > size[0] or box[3] > size[1]:
                raise ValueError('Checklist text outside page: '+text)
            draw.text(position, text, font=fonts[key], fill=a.get('fill', svg.attrib.get('fill', 'black')), anchor=anchor)
        elif tag == 'rect':
            x, y, w, h = (float(a[n]) for n in ('x', 'y', 'width', 'height'))
            draw.rectangle((x, y, x+w-1, y+h-1), fill=a.get('fill', 'black'),
                           outline=a.get('stroke'), width=int(a.get('stroke-width', '1')))
        elif tag == 'line':
            draw.line(tuple(float(a[n]) for n in ('x1', 'y1', 'x2', 'y2')),
                      fill=a.get('stroke', 'black'), width=int(a.get('stroke-width', '1')))
        else:
            raise ValueError('Unsupported checklist SVG element: '+tag)
    return image


def render_navigation(page, theme, regular, bold):
    from PIL import Image, ImageDraw, ImageFont
    image = Image.new('RGBA', (1024, 1536), theme['background'])
    draw = ImageDraw.Draw(image)
    fonts = {}

    def font(size, heavy=False):
        key = (size, heavy)
        if key not in fonts:
            fonts[key] = ImageFont.truetype(str(bold if heavy else regular), size)
        return fonts[key]

    def text(x, y, value, size=28, heavy=False, color='text', anchor='lt'):
        face = font(size, heavy)
        box = draw.textbbox((x, y), value, font=face, anchor=anchor)
        if box[0] < 0 or box[2] > 1024 or box[1] < 0 or box[3] > 1536:
            raise ValueError('Text outside kneeboard: '+value)
        draw.text((x, y), value, font=face, fill=theme[color], anchor=anchor)

    def wrap(value, width, size=28, heavy=False):
        lines = []
        for paragraph in value.split('\n'):
            line = ''
            for word in paragraph.split():
                if draw.textlength(word, font=font(size, heavy)) > width:
                    raise ValueError('Unbreakable kneeboard word: '+word)
                candidate = (line+' '+word).strip()
                if line and draw.textlength(candidate, font=font(size, heavy)) > width:
                    lines.append(line)
                    line = word
                else:
                    line = candidate
            lines.append(line)
        return lines

    text(48, 38, 'AH-6L  /  '+page['group'], 24, True, 'accent')
    text(976, 38, page['index'], 24, True, 'accent', 'rt')
    text(48, 88, page['title'], 44, True)
    text(48, 145, page['subtitle'], 26, False, 'muted')
    draw.line((48, 183, 976, 183), fill=theme['accent'], width=3)
    y = 207
    for section in page['sections']:
        style = section.get('style')
        boxed = style in ('callout', 'warning')
        x = 66 if boxed else 48
        width = 958-x if boxed else 928
        title_lines = wrap(section['title'], width, 27, True)
        body = [wrap(paragraph, width) for paragraph in section.get('body', [])]
        rows = [(label, wrap(value, width-244)) for label, value in section.get('rows', [])]
        height = len(title_lines)*35+sum(len(lines)*37+8 for lines in body)
        height += sum(max(1, len(lines))*37+14 for _, lines in rows)
        if boxed:
            height += 30
        if y+height > 1440:
            raise ValueError('Kneeboard overflow: '+page['output']+' / '+section['id']+' ends at '+str(y+height))
        if boxed:
            draw.rectangle((48, y-8, 976, y+height-8), fill=theme['surface'])
            draw.rectangle((48, y-8, 52, y+height-8), fill=theme['warning' if style == 'warning' else 'accent'])
            y += 15
        heading_color = 'warning' if style == 'warning' else 'accent'
        for line in title_lines:
            text(x, y, line, 27, True, heading_color)
            y += 35
        for lines in body:
            for line in lines:
                text(x, y, line)
                y += 37
            y += 8
        for label, lines in rows:
            if draw.textlength(label, font=font(26, True)) > 226:
                raise ValueError('Kneeboard row label too wide: '+label)
            text(x, y, label, 26, True, 'accent')
            for i, line in enumerate(lines):
                text(x+244, y+i*37, line)
            y += max(1, len(lines))*37+14
            draw.line((x, y-7, x+width, y-7), fill=theme['rule'])
        if boxed:
            y += 15
        y += 16
    draw.line((48, 1470, 976, 1470), fill=theme['rule'], width=2)
    text(48, 1490, 'DCS-adapted controls | Simulator use only', 21, False, 'muted')
    return image


def dds_with_mips(image):
    from PIL import Image
    levels = []
    while True:
        stream = io.BytesIO()
        image.save(stream, format='DDS')  # Lossless RGBA8; no block-compression text artifacts.
        levels.append(stream.getvalue())
        if image.size == (1, 1):
            break
        image = image.resize(tuple(max(1, n//2) for n in image.size), Image.Resampling.LANCZOS)
    header = bytearray(levels[0][:128])
    if header[:4] != b'DDS ' or header[84:88] != b'\0'*4:
        raise ValueError('Unexpected Pillow DDS format')
    struct.pack_into('<I', header, 8, struct.unpack_from('<I', header, 8)[0] | 0x20000)
    struct.pack_into('<I', header, 28, len(levels))
    struct.pack_into('<I', header, 108, 0x1000 | 0x8 | 0x400000)
    return bytes(header)+b''.join(level[128:] for level in levels)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--font', type=Path, default=Path(os.environ.get('WINDIR', 'C:/Windows'))/'Fonts/arial.ttf')
    parser.add_argument('--bold-font', type=Path, default=Path(os.environ.get('WINDIR', 'C:/Windows'))/'Fonts/arialbd.ttf')
    parser.add_argument('--output', type=Path, required=True, help='Fresh directory under the configured build workdir')
    args = parser.parse_args()
    output = safe_output(args.output)
    if not output.is_relative_to(output_root()) or output.exists():
        parser.error('--output must be a fresh directory under the configured build workdir')
    if not args.font.is_file() or not args.bold_font.is_file():
        parser.error('Supply existing Arial regular/bold font paths; fonts are not redistributed')
    spec = catalogue()
    # Render and check layout before creating the output directory.
    images = [(page, render(ROOT/'Assets/Source/Kneeboard'/page['source'], args.font, args.bold_font)
               if 'source' in page else render_navigation(page, spec['theme'], args.font, args.bold_font))
              for page in spec['pages']]
    output.mkdir(parents=True)
    hashes = {}
    for page, image in images:
        destination = output/page['output']
        if destination.suffix == '.dds':
            image.save(output/'Checklist.png')
            destination.write_bytes(dds_with_mips(image))
        else:
            image.save(destination)
        hashes[page['output']] = hashlib.sha256(destination.read_bytes()).hexdigest()
    receipt = {'schema': 1, 'runtime_sha256': hashes,
               'renderer_sha256': hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
               'source_sha256': {p.name: hashlib.sha256(p.read_bytes()).hexdigest()
                                 for p in (ROOT/'Assets/Source/Kneeboard').iterdir() if p.is_file()},
               'font_sha256': {name: hashlib.sha256(p.read_bytes()).hexdigest()
                               for name, p in (('regular', args.font), ('bold', args.bold_font))}}
    (output/'render.json').write_text(json.dumps(receipt, indent=2)+'\n', encoding='utf-8')
    print('Rendered eight dark kneeboards (first DDS has mipmaps): '+str(output))


if __name__ == '__main__':
    main()
