"""Author, 16 Dec 2026. Rebuild the winter bar from its *frozen* artist sources.
The player only needs 42/. No subscription files are inputs to this packer.
With no arguments, validate every installed byte against the production manifest.
Rebuilding requires the current local jar first. Full light transport is CPU-only.
"""
import argparse
import hashlib
import re
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[2]
MANIFEST = Path(__file__).with_name('materials.sha256')
PREFIX = '42/media/knox/winter'
LAYERS = ('light', 'storm', 'rays', 'true', 'cycle', 'blizzard', 'dlss', 'thaw')

def atlas(thaw, art, jdk):
    # Use the approved rasterizer, including its exact Java2D fonts, grain sequence,
    # coverage and top-to-bottom rows. No image codec or premultiplication.
    book = (thaw/'WindPrint.java').read_text(encoding='utf-8')
    begin = book.index('    static int upload()')
    finish = book.index('        pixels.flip();', begin)
    cut = book.index('\n    }', finish)
    draw = book[begin:finish].replace('static int upload()', 'public static void main(String[] args) throws Exception')
    draw = draw.replace('BufferUtils.createByteBuffer', 'ByteBuffer.allocate')
    draw += '        java.nio.file.Files.write(java.nio.file.Path.of(args[0]), pixels.array());'
    code = (book[:begin] + draw + book[cut:]).replace('import org.lwjgl.BufferUtils;', '')
    code = code.replace('import static org.lwjgl.opengl.GL33.*;', '')
    with tempfile.TemporaryDirectory() as work:
        path = Path(work)
        source = path/'WindPrint.java'
        source.write_text(code, encoding='utf-8')
        subprocess.run([jdk/'javac', '--release', '17', '-encoding', 'UTF-8', '-d', path,
                        source, art/'bar_thaw/ScuffedPrint.java'], check=True)
        dst = path/'paper.bin'
        subprocess.run([jdk/'java', '-Djava.awt.headless=true', '-cp', path,
                        'knox.java.WindPrint', dst], check=True)
        if dst.stat().st_size != 2048*2304*4:
            raise ValueError('Unexpected paper atlas size')
        return dst.read_bytes()


# These are authored in the game. A rebuild from an older study must
# leave the live inspection's lighting and fabric response intact.
GAME_SHADERS = {'light/lighting.glsl', 'storm/shading.glsl', 'cycle/clock.glsl', 'cycle/bulb.glsl', 'cycle/lightV.glsl', 'cycle/stringV.glsl', 'true/paths.glsl', 'rays/shading.glsl',
                'thaw/crystals.glsl', 'thaw/tumbler_finish.glsl', 'thaw/spark.glsl', 'cycle/fixtures.glsl', 'true/yard.glsl', 'thaw/facade.glsl', 'true/beads.glsl', 'rays/polish.glsl', 'storm/details.glsl', 'rays/nap.frag', 'true/finish.glsl', 'true/materials.glsl', 'true/tuft.glsl',
                'light/lights.glsl', 'thaw/shaft_coverage.glsl'}


def floor_mesh(file, crates):
    """Author, 21 Dec 2026. Bake only the visible triangles of the two .x files.
    The watch study masks the broken dispenser and carton after loading. Drop
    their vertices as well, so neither the classic path nor collision sees them.
    """
    s = file.read_text(encoding='ascii').splitlines()
    start = next(i+1 for i, t in enumerate(s) if t.startswith(' Mesh '))
    n = int(s[start].strip(' ;'))
    faces = start+n+1
    count = int(s[faces].strip(' ;'))
    normals = s.index('  MeshNormals {')+1
    tex = s.index('  MeshTextureCoords c1 {')+1
    mat = s.index('  MeshMaterialList {')+2
    if ((n, count) != ((19710, 6570) if crates else (7716, 2828))
            or s[faces:faces+count+1] != s[normals+n+1:normals+n+count+2]
            or s[start] != s[normals] or s[start] != s[tex]
            or any(t.strip(' ,;') != '0' for t in s[mat+1:mat+count+1])):
        raise ValueError('Different floor layout in '+str(file))
    keep = [i for i in range(n) if (10614 <= i < 14838 if crates else not 6252 <= i < 6288)]
    remap = {i: j for j, i in enumerate(keep)}
    indices = []
    for t in s[faces+1:faces+count+1]:
        a, b, c = map(int, t.strip(' ,;').removeprefix('3;').split(','))
        if not any(i in remap for i in (a, b, c)):
            continue
        indices.append(f'  3;{remap[a]},{remap[b]},{remap[c]};,')
    if len(indices) != (1408 if crates else count-12):
        raise ValueError('Incomplete floor selection in '+str(file))
    indices[-1] = indices[-1][:-1]+';'
    for i, size, data in [(tex, n, [s[tex+1+j] for j in keep]),
                          (mat, count, ['   0,']*len(indices)),
                          (normals+n+1, count, indices),
                          (normals, n, [s[normals+1+j] for j in keep]),
                          (faces, count, indices),
                          (start, n, [s[start+1+j] for j in keep])]:
        data[-1] = data[-1][:-1]+';'
        s[i:i+1+size] = [f'  {len(data)};', *data]
    text = '\n'.join(s)+'\n'
    return text.replace('bar_stage_cig_machine', 'bar_empty_crates').encode('ascii')


def window_trim(file):
    '''Author, 21 Dec 2026. Seat both reveals behind the casing, proud of the yard jambs.'''
    head, mesh = file.read_text(encoding='ascii').split(' Mesh bar_trim {')
    lines = mesh.splitlines(keepends=True)
    if int(lines[1].strip(' ;\n')) != 864:
        raise ValueError('Check the K-92 window trim layout')
    # The .x file holds six quads per timber. Keep the finish, UVs and vertex order.
    def plane(part, axis, old, new):
        changed = 0
        for i in range(2 + 24 * part, 2 + 24 * (part + 1)):
            values = lines[i].split(';')
            if abs(float(values[axis]) * 1.22 - old) < .00001:
                values[axis] = f'{new / 1.22:.6f}'
                lines[i] = '  ' + ';'.join(values).lstrip()
                changed += 1
        if changed != 12:
            raise ValueError('Check the K-92 window joint')
    for post, left, right in ((14, -2.2, -.7), (22, .6, 2.4)):
        # Upper casing spans both posts. End each upright at its underside.
        for part in (post, post + 1):
            plane(part, 1, 2.59, 2.5)
        for part in range(post + 4, post + 8):
            plane(part, 2, -8., -8.02)
        # Exterior posts in bar_yard share x all the way to z=-8.231.
        # A small inset lip leaves only a single surface facing the opening.
        plane(post + 4, 0, left, left + .003)
        plane(post + 5, 0, right, right - .003)
        for part in (post + 4, post + 5, post + 6):
            plane(part, 1, 2.5, 2.49)
    # Author, 21 Dec. The door returns were still flush with the porch.
    for part in (30,31):
        plane(part,1,2.24,2.15)
    for part in (33,34,35):
        plane(part,2,-8.,-8.02)
    plane(33,0,3.3,3.303)
    plane(34,0,4.4,4.397)
    for part in (33,34,35):
        plane(part,1,2.15,2.14)
    return (head + ' Mesh bar_trim {' + ''.join(lines)).encode('ascii')


def chair(file):
    # The five joinery meshes share a 132-vertex stretcher. Rear legs
    # are 224 mm behind the centre in both styles at stretcher height.
    s = file.read_text(encoding='ascii').splitlines()
    base = s.index(f' Mesh {file.stem} {{')+2
    for i in range(base+2064,base+2196):
        xyz = s[i].split(';')
        if not .16 < float(xyz[1])*1.22 < .21 or abs(float(xyz[2])*1.22) > .062:
            raise ValueError(f'Unexpected stretcher in {file.name}')
        xyz[2] = f'{float(xyz[2])-.224/1.22:.7f}'
        s[i] = ';'.join(xyz)
    return ('\n'.join(s)+'\n').encode('ascii')


def rafters(file):
    # Frozen stage mesh has one vertex per triangle corner. The motor,
    # ceiling mount and cord precede the three independent lamp mounts.
    s = file.read_text(encoding='ascii').splitlines()
    pos = s.index(' Mesh bar_stage_rafters {') + 1
    norm = s.index('  MeshNormals {') + 1
    uv = s.index('  MeshTextureCoords c1 {') + 1
    mat = s.index('  MeshMaterialList {') + 2
    n, first, end = 22578, 21180, 22038
    for at in (pos, norm):
        if s[at].strip() != f'{n};' or s[at+n+1].strip() != f'{n//3};':
            raise ValueError('Unexpected rafters revision')
        for i in range(0,n,3):
            if s[at+n+2+i//3].strip(' ;,') != f'3;{i},{i+1},{i+2}':
                raise ValueError('Expected independent triangle corners')
    for at,step in ((uv,1),(mat,3),(norm+n+1,3),(norm,1),(pos+n+1,3),(pos,1)):
        s[at] = f'  {(n-end+first)//step};'
        if at in (norm+n+1,pos+n+1):
            # Sequential indices remain valid. Keep the final terminator.
            del s[at+1+(n-end+first)//3:at+1+n//3]
            s[at+(n-end+first)//3] = s[at+(n-end+first)//3][:-1] + ';'
        else:
            del s[at+1+first//step:at+1+end//step]
    return (chr(10).join(s)+chr(10)).encode('ascii')


# Vertex spans in the frozen, triangulated stage props.
TABLE_CUTS = {
    # Beer bottle between the ashtray and the playing cards.
    'bar_stage_smoker_things.x': (3162, 1054, [(1950, 2730)]),
    # Stub, wick and the separate wax drips at the end of the mesh.
    'bar_stage_map_things.x': (1392, 464, [(72, 486), (1140, 1392)]),
    # Corn tin and lid, then candle, shards and broken bottle. Keep papers and rings.
    'bar_stage_sides.x': (53451, 17817, [(15966, 16338), (16704, 17682)]),
}


def watch_materials(watch):
    import fir, trophy
    scene = watch/'scene068'
    media = scene/'media'
    for name in ('bar_models.txt', 'bar_vp.txt'):
        text = (media/'knox'/name).read_text(encoding='utf-8-sig')
        if name == 'bar_models.txt':
            text, n = re.subn(r'    model (?:Pool|Fan)\n    \{[^}]*\}\n', '', text)
            if n > 2 or 'bar_pool' in text or 'bar_stage_cig_machine' not in text:
                raise ValueError('Check the 06.8 scene selection')
            text = text.replace('CigMachine', 'EmptyCrates').replace('bar_stage_cig_machine', 'bar_empty_crates')
            text = fir.register(trophy.register(text))
        yield '42/media/knox/'+name, text.encode('utf8')
    yield '42/media/textures/knoxmenu/bar_trophy.png', trophy.atlas()
    yield '42/media/textures/knoxmenu/bar_fir.png', fir.atlas()
    yield '42/media/models_X/knoxmenu/bar_fir.x', fir.build(media/'models_X/knoxmenu/bar_stage_antlers.x')
    for folder, ext in [('models_X', '.x'), ('textures', '.png')]:
        for file in sorted((media/folder/'knoxmenu').glob('bar_*'+ext)):
            if file.stem in ('bar_pool', 'bar_stage_fan'):
                continue
            name = file.name
            if name == 'bar_stage_cig_machine.x':
                name, data = 'bar_empty_crates.x', floor_mesh(file, True)
            elif name == 'bar_stage_antlers.x':
                data = trophy.build(file)
            elif name == 'bar_stage_rafters.x':
                data = rafters(file)
            elif name.startswith('bar_join_Chair') and ext == '.x':
                data = chair(file)
            elif name in TABLE_CUTS:
                from forest import cut_mesh
                data = cut_mesh(file, file.stem, *TABLE_CUTS[name])
            elif name == 'bar_jukebox.x':
                from forest import cut_mesh
                # Only the snow sweep on the arched lid.
                data = cut_mesh(file, 'bar_jukebox', 6700, 3076, [(6470,6542)])
            elif name == 'bar_stage_boards.x':
                from forest import fit_boards
                data = fit_boards(file.read_bytes())
            elif name == 'bar_yard.x':
                from forest import open_yard
                data = open_yard(file)
            elif name == 'bar_trim.x':
                data = window_trim(file)
            elif name == 'bar_stage_trash.x':
                data = floor_mesh(file, False)
            else:
                data = file.read_bytes()
            yield '42/media/'+folder+'/knoxmenu/'+name, data
    for name in ('response', 'shading'):
        rel = f'rays/{name}.glsl'
        shader = ROOT/PREFIX/rel if rel in GAME_SHADERS else scene/(name+'.glsl')
        yield f'{PREFIX}/{rel}', shader.read_bytes()
    for name in ('air_resolve', 'light_grid', 'ray_filter', 'shaft_coverage', 'snowpack', 'soft_shadows', 'spark'):
        rel = f'thaw/{name}.glsl'
        shader = ROOT/PREFIX/rel if rel in GAME_SHADERS else scene/(name+'.glsl')
        yield f'{PREFIX}/{rel}', shader.read_bytes()
    for name, code in zip(('tumbler_view', 'tumbler_finish'),
                          (watch/'tumbler.glsl').read_text(encoding='utf8').split('// Finish the tumbler.'), strict=True):
        rel = f'thaw/{name}.glsl'
        yield f'{PREFIX}/{rel}', (ROOT/PREFIX/rel).read_bytes() if rel in GAME_SHADERS else code.encode('utf8')





# Author, 21 Dec 2026. All five light volumes end up in RGBA16F.
# Reproduce Java's separate float multiply and add exactly once, then
# store the half values that the card already receives. W is visibility.
def lighting(build):
    import struct
    fp = struct.Struct('<f')
    def single(x):
        return fp.unpack(fp.pack(x))[0]

    def encode(data):
        # Match the measured GL upload, including ties and subnormals:
        # round the significand first, then shift into the half exponent.
        import array
        import sys
        bits = array.array('I', data)
        out = array.array('H')
        if sys.byteorder == 'big':
            bits.byteswap()
        for v in bits:
            magnitude = (v & 0x7fffffff) + 0x1000
            exponent = magnitude >> 23
            if exponent < 113:
                code = (0x800000 | (magnitude & 0x7fffff)) >> (126-exponent)
            elif exponent < 143:
                code = (magnitude >> 13) - 0x1c000
            else:
                raise ValueError('Non-finite or out-of-range winter radiance')
            out.append((v >> 16 & 0x8000) | code)
        if sys.byteorder == 'big':
            out.byteswap()
        return out.tobytes()

    for name, count in (('room', 61*16*63), ('counter', 140*24*54)):
        raw = (build/'bar_light'/(name+'.bin')).read_bytes()
        bounce = (build/'bar_storm'/('bounce-'+name+'.bin')).read_bytes()
        if len(raw) != count*96 or len(bounce) != len(raw):
            raise ValueError('Incomplete light volume: '+name)
        yield name+'.bin', encode(raw)
        full = struct.Struct('<4f')
        out = bytearray(len(raw))
        a, b = single(6.85), single(5.25)
        for k in range(0, len(raw), full.size):
            x, y, z, w = full.unpack_from(raw, k)
            r, g, blue, _ = full.unpack_from(bounce, k)
            scale = a if k < count*64 else b
            full.pack_into(out, k, x+single(scale*r), y+single(scale*g), z+single(scale*blue), w)
        yield 'bounce-'+name+'.bin', encode(out)
    atlas = (build/'bar_storm/reflections.bin').read_bytes()
    if len(atlas) != 36*256*256*16:
        raise ValueError('Incomplete reflection atlas')
    yield 'reflections.bin', encode(atlas)


def materials(reference, watch, jdk):
    build = reference/'java/build'
    art = reference/'.claude/mockups'
    code = (build/'bar_thaw/KnoxBarFrame.java').read_text(encoding='utf-8')
    for layer in LAYERS:
        for path in sorted((art/('bar_'+layer)).iterdir()):
            if layer == 'rays' and path.name in ('response.glsl', 'shading.glsl'):
                continue
            if path.suffix not in ('.glsl', '.vert', '.frag') and path.name != 'object.vert.inc':
                continue
            if '"'+path.name+'"' in code:
                rel = layer+'/'+path.name
                source = ROOT/PREFIX/rel if rel in GAME_SHADERS else path
                yield f'{PREFIX}/{rel}', source.read_bytes()
        if layer == 'thaw':
            from forest import atlas as fir_atlas, forest
            yield f'{PREFIX}/canopy.png', fir_atlas()
            yield f'{PREFIX}/street.bin', forest()
    yield f'{PREFIX}/paper.bin', atlas(build/'bar_thaw', art, jdk)
    yield from watch_materials(watch)
    # The source triangles and room placements above must be present before
    # shooting any rays. This also keeps removed objects out of reflections.
    from light_bake import trace
    with tempfile.TemporaryDirectory() as temporary:
        work = Path(temporary)
        trace(ROOT, art, jdk, work)
        for name in ('links.bin', 'trees.bin'):
            yield f'{PREFIX}/{name}', (work/'bar_rays'/name).read_bytes()
        for name, data in lighting(work):
            yield f'{PREFIX}/{name}', data


def run():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--reference', type=Path)
    parser.add_argument('--watch', type=Path, help='Frozen K-92 study including scene068')
    parser.add_argument('--jdk', type=Path, default=Path.home()/'Zomboid/tools/jdk-25/bin')
    parser.add_argument('--write', action='store_true', help='Install regenerated data and replace the developer manifest')
    args = parser.parse_args()
    if args.write and not args.reference:
        parser.error('a verified --reference is required for --write')
    if bool(args.reference) != bool(args.watch):
        parser.error('both --reference (16 Dec) and --watch (06.8) are required to rebuild')
    if args.reference:
        lines = []
        for name, data in materials(args.reference, args.watch, args.jdk):
            path = ROOT/name
            if args.write and (not path.exists() or path.read_bytes() != data):
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes(data)
            lines.append(hashlib.sha256(data).hexdigest()+'  '+name+'\n')
        text = ''.join(sorted(lines, key=lambda x: x[66:]))
        if args.write:
            MANIFEST.write_text(text, encoding='ascii', newline='\n')
        elif MANIFEST.read_text(encoding='ascii') != text:
            raise SystemExit('The rebuilt material set differs from the frozen version.')
    sizes = 0
    known = set()
    for entry in MANIFEST.read_text(encoding='ascii').splitlines():
        expected, name = entry.split('  ', 1)
        file = ROOT/name
        if not file.is_file() or hashlib.sha256(file.read_bytes()).hexdigest() != expected:
            raise SystemExit('Wrong or missing asset '+name)
        sizes += file.stat().st_size
        known.add(name)
    for file in (ROOT/PREFIX).rglob('*'):
        if file.is_file() and file.relative_to(ROOT).as_posix() not in known:
            raise SystemExit('Unlisted asset '+str(file))
    print('Winter materials:', len(known), 'files,', sizes, 'bytes verified')


if __name__ == '__main__':
    run()
