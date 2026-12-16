"""Original procedural designs. Run inside the pinned Blender via model.py."""
import sys
from math import cos, sin, pi, tau, radians
from pathlib import Path

import bpy
from mathutils import Vector

V = Vector
Z = V((0, 0, 1))
X = V((1, 0, 0))
Y = V((0, 1, 0))
O = V((0, 0, 0))
# Palette in display sRGB. One color attribute, three surface finishes.
INK, WOOD, RED = '15263A', '692C34', 'C54A38'
SEA, JADE, MINT = '10475B', '167F86', '62D8BD'
BRASS, GOLD, LIGHT = 'B56A33', 'F7BC58', 'FFDF92'
STONE, WHITE, SHADE = 'A3C4C4', 'FFF1D3', '507184'
PEACH, FIRE, AURA = 'FF7552', 'FFB64C', '7AFFF3'
low = False


def unit(a):
    return V((cos(a), sin(a), 0))


def srgb(code):
    return tuple(int(code[i:i + 2], 16) / 255 for i in (0, 2, 4)) + (1,)


def finishes():
    result = []
    for label, metal, rough, emit in [('Lacquer', .08, .41, 0), ('Gilt', .68, .29, 0),
                                     ('Spirit light', .08, .32, 1.2)]:
        mat = bpy.data.materials.new(label)
        mat.use_nodes = True
        tree = mat.node_tree
        bsdf = tree.nodes.get('Principled BSDF')
        attr = tree.nodes.new('ShaderNodeVertexColor')
        attr.layer_name = 'Pigment'
        attr.location = (-540, 320)
        tree.links.new(attr.outputs['Color'], bsdf.inputs['Base Color'])
        bsdf.inputs['Metallic'].default_value = metal
        bsdf.inputs['Roughness'].default_value = rough
        if emit:
            # The export also has a constant emissive factor; no texture baking needed.
            bsdf.inputs['Emission Color'].default_value = (.24, .12, .035, 1)
            bsdf.inputs['Emission Strength'].default_value = emit
        result.append(mat)
    return result


class Batch:
    """Merge pieces by rigid motion, without per-tile or per-post scene nodes."""
    def __init__(self):
        self.verts, self.faces, self.colors = [], [], []

    def grid(self, rows, paint, wrap=True, caps=True):
        start = len(self.verts)
        n = len(rows[0])
        for row in rows:
            self.verts.extend(row)
        for i in range(len(rows) - 1):
            a = start + n * i
            color = paint[i] if isinstance(paint, list) else paint
            for j in range(n if wrap else n - 1):
                b, c = a + j, a + (j + 1) % n
                self.faces.append((b, c, c + n, b + n))
                self.colors.append(color)
        if caps:
            end = len(self.verts)
            self.faces.extend((tuple(reversed(range(start, start + n))), tuple(range(end - n, end))))
            self.colors.extend([paint[0], paint[-1]] if isinstance(paint, list) else [paint, paint])

    def lathe(self, p, profile, paint, n=12, oval=1, phase=0):
        ring = [V((cos(a), sin(a) * oval, 0)) for a in (phase + tau*i/n for i in range(n))]
        self.grid([[p + d*r + Z*h for d in ring] for h, r in profile], paint)

    def ball(self, p, r, paint, ratio=1, oval=1, n=12):
        k = 4 if low else 8
        angles = [-1.44 + 2.88*i/k for i in range(k + 1)]
        self.lathe(p, [(sin(a)*r*ratio, cos(a)*r) for a in angles], paint,
                   max(5, n//2) if low else n, oval)

    def tube(self, path, r, paint, n=6, axis=None, aspect=1):
        # Parallel transport a radial vector through bends to avoid sudden twist.
        rows = []
        for i, p in enumerate(path):
            d = (path[min(i + 1, len(path)-1)] - path[max(0, i-1)]).normalized()
            if axis is None:
                axis = X if abs(d.x) < .9 else Y
            axis = (axis - d * d.dot(axis)).normalized()
            v = d.cross(axis) * aspect
            radius = r[i] if isinstance(r, list) else r
            rows.append([p + radius*(axis*cos(tau*j/n) + v*sin(tau*j/n)) for j in range(n)])
        self.grid(rows, paint)

    def beam(self, p, q, w, h, paint):
        d = (q - p).normalized()
        x = (Z.cross(d) if abs(d.z) < .99 else X).normalized() * (w/2)
        y = d.cross(x.normalized()) * (h/2)
        self.grid([[v-x-y, v+x-y, v+x+y, v-x+y] for v in (p, q)], paint)

    def hoop(self, p, r, w, paint, u=X, v=Y, n=32):
        self.tube([p + r * (u*cos(tau*i/n) + v*sin(tau*i/n)) for i in range(n+1)],
                  w, paint, 4 if low else 6, u.cross(v))

    def build(self, name, pivot=O):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.verts, [], self.faces)
        attr = mesh.color_attributes.new(name='Pigment', type='BYTE_COLOR', domain='CORNER')
        palette = {c: srgb(c) for c in set(self.colors)}
        slots = {}
        for face, color in zip(mesh.polygons, self.colors):
            group = 1 if color in (GOLD, BRASS, LIGHT) else 2 if color in (PEACH, FIRE, AURA) else 0
            if low and name.startswith(('Lamp', 'Silk', 'Sleeve', 'Hair')):
                group = 0
            if group not in slots:
                slots[group] = len(slots)
                mesh.materials.append(materials[group])
            face.material_index = slots[group]
            for i in face.loop_indices:
                attr.data[i].color_srgb = palette[color]
        mesh.update()
        obj = bpy.data.objects.new(name, mesh)
        scene.collection.objects.link(obj)
        obj.location = pivot
        return obj


def animate(obj, motion):
    base = obj.location.copy()
    for frame in range(0, 97, 6):
        offset, angles = motion(tau * (frame % 96) / 96)
        obj.location = base + offset
        obj.rotation_euler = angles
        for field in ('location', 'rotation_euler'):
            obj.keyframe_insert(data_path=field, frame=frame)


def roof(m, radius, height, rise, upper=False):
    # Quadratic sag along the slope; only the outer corners kick upwards.
    steps, spans = (4, 6) if low else (10, 18)
    size = .66 if upper else 1
    for k in range(6):
        a = k*pi/3
        u, v = unit(a), unit(a + pi/3)

        def point(t, s):
            f = (.045 if upper else .315)
            lift = .53 * size * abs(2*s - 1)**2.8 * t**3
            return u.lerp(v, s)*(radius*(f+(1-f)*t)) + Z*(height + rise*(1-t)**2 + lift)

        def strip(t):
            return [point(t, j/spans) for j in range(spans+1)]

        # Reverse strip order for outward normals on the top surface.
        m.grid([strip(i/steps) for i in range(steps, -1, -1)],
               [JADE if i % 2 == 0 else '136D79' for i in range(steps)], False, False)
        edge = strip(1)
        m.grid([[p-Z*.14*size for p in edge], edge], WOOD, False, False)
        m.grid([[p-Z*.14*size for p in strip(i/steps)] for i in range(steps+1)],
               '492538', False, False)
        m.tube(edge, .047*size, GOLD, 4 if low else 7)
        m.tube([p-Z*.14*size for p in edge], .033*size, BRASS, 4)
        if not low:
            for j in range(1, spans):
                pts = [point(i/steps, j/spans) + Z*.014 for i in range(steps + 1)]
                m.tube(pts, [.011 + i*.002*size for i in range(steps+1)],
                       '309C9C' if j % 2 else SEA, 5)
                m.tube([pts[-1], pts[-1] + u.lerp(v, j/spans)*.064], .046*size, BRASS, 8)
            for i in (2, 4, 6, 8):
                m.tube(strip(i/steps), .013, SEA, 4)
        crest = [point(i/steps, 0) + Z*.058*size for i in range(steps + 1)]
        tip = crest[-1]
        crest += [tip + (u*.13+Z*.18)*size, tip + (u*.21+Z*.42)*size]
        m.tube(crest, [.08*size]*(steps+1) + [.064*size, .01], GOLD, 5 if low else 8)
        if not low:
            m.tube([tip-u*.43*size-Z*.18*size, tip-u*.23*size+Z*.07*size,
                    tip-u*.17*size+Z*.22*size, tip-u*.29*size+Z*.27*size],
                   [.09*size, .066*size, .04*size, .016], LIGHT)
            m.ball(tip - u*.115*size + Z*.068*size, .073*size, AURA, n=8)


def foundation(m):
    m.lathe(O, [(0, 2.38), (.09, 2.56), (.17, 2.56), (.21, 2.43), (.38, 2.43),
                (.40, 2.5), (.46, 2.58), (.54, 2.58), (.59, 2.51)],
            [SHADE, STONE, BRASS, SEA, GOLD, SHADE, STONE, WHITE], 6)
    for i in range(3):
        p = Y*(-2.73+i*.225) + Z*(.08+.15*i)
        m.beam(p-X*.86, p+X*.86, .34, .16, STONE)
        m.beam(p-X*.9+Z*.08, p+X*.9+Z*.08, .36, .045, WHITE)
        if not low:
            m.beam(p-X*.85-Y*.17, p+X*.85-Y*.17, .018, .026, GOLD)
    for k in range(6):
        u, v = unit(k*pi/3), unit((k+1)*pi/3)
        post = u*2.05
        m.lathe(post, [(.59,.205),(.74,.205),(.8,.16),(.87,.16),(.91,.128),
                       (3.08,.128),(3.17,.17),(3.27,.17)],
                [SHADE, STONE, GOLD, WOOD, RED, GOLD, WOOD], 6 if low else 12)
        if not low:
            for z in (1., 1.12, 2.99):
                m.lathe(post, [(z,.135),(z+.03,.135)], GOLD, 12)
            # Lotus-shaped medallion in the center of each foundation panel.
            c = (u+v)*1.22 + Z*.295
            m.tube([c, c + (u+v)*.018], .083, GOLD, 4)
            for f in (-1, 1):
                m.beam(c + (u-v)*f*.14, c + (u-v)*f*.92, .025, .024, BRASS)
        # Layered beams and orthogonal corbel stacks.
        m.beam(post+Z*3.24, v*2.05+Z*3.24, .23, .21, WOOD)
        m.beam(post+Z*3.17, v*2.05+Z*3.17, .25, .034, GOLD)
        for j, d in enumerate((u, Z.cross(u), u)):
            p = post + Z*(3.09+j*.128)
            m.beam(p-d*(.27+j*.16), p+d*(.27+j*.16), .22, .125, [SEA, RED, BRASS][j])
        if k == 4:
            continue
        for z, w, col in ((.74,.09,WOOD), (1.13,.1,RED), (1.205,.052,GOLD)):
            m.beam(post+Z*z, v*2.05+Z*z, w+.055, w, col)
        count = 4 if low else 8
        for j in range(1, count):
            p = post.lerp(v*2.05, j/count)
            m.beam(p+Z*.76, p+Z*1.13, .066, .066, WOOD)
            if not low:
                m.lathe(p, [(.89,.052),(.98,.07),(1.06,.052)], GOLD, 4)
        if not low:
            for s in (.16, .84):
                orig = post.lerp(v*2.05, s) + Z*2.96
                m.hoop(orig, .18, .027, GOLD, u-v, Z, 8)
                m.beam(orig + Z*.14, orig + Z*.23, .08, .08, WOOD)


def lantern(k, anchor):
    m = Batch()
    m.tube([O, -Z*.27], .016, BRASS, 4)
    profile = [(-.77,.072), (-.7,.092), (-.64,.151), (-.47,.176), (-.34,.14), (-.29,.09), (-.25,.09)]
    m.lathe(O, profile, [GOLD, RED, PEACH, FIRE, RED, GOLD], 6 if low else 12)
    m.tube([-Z*.76, -Z*.9, -Z*1.14], [.016,.044,.062], [GOLD, RED], 5)
    if not low:
        for j in range(6):
            m.tube([unit(j*pi/3)*(r+.002)+Z*z for z,r in profile], .009, GOLD, 4)
        m.ball(-Z*.855, .047, AURA, n=8)
    animate(m.build(f'Lamp_{k+1}', anchor), lambda t: (
        O, (.09*sin(2*t+k), .18*sin(t+k*.6)+.09, .12*sin(t))))


def pavilion():
    m = Batch()
    foundation(m)
    roof(m, 3.04, 3.59, 1.12)
    m.lathe(O, [(4.46,1.03),(4.70,1.03),(4.78,.96),(5.04,.96),(5.12,1.12)],
            [WOOD,GOLD,RED,SEA], 6)
    roof(m, 1.82, 5.06, 1.12, True)
    m.lathe(O, [(6.07,.24),(6.18,.24),(6.29,.12),(6.35,.19),(6.46,.078),
                (6.71,.06),(6.94,.008)], [BRASS, GOLD, SEA, GOLD, LIGHT, GOLD], 8 if low else 16)
    m.ball(Z*6.55, .123, AURA, 1.25)
    for k in range(6):
        d = unit(pi*k/3)
        lantern(k, d*2.84+Z*3.85)
        # Split tails suspended at opposite bracket ends, caught by a sea breeze.
        if k in (0, 3):
            silk = Batch()
            for j in (0, 1):
                steps = 6 if low else 16
                waves = [i/steps for i in range(steps+1)]
                line = [d*(.65*t+.12*sin(8*t-j*.6)) + Y*(j-.5)*t*.42
                        - Z*t*(1.96-j*.45) for t in waves]
                widths = [.067+.05*sin(t*pi) if t < 1 else .005 for t in waves]
                silk.tube(line, widths, [MINT if j else JADE]*(steps-1)+[GOLD],
                          4, d, .11)
                if not low:
                    silk.tube([p + d*w*.94 for p,w in zip(line, widths)], .009, LIGHT, 4)
            animate(silk.build(f'Silk_{k}', d*2.51 + Z*3.22), lambda t: (
                O, (.17*sin(t), .15*sin(2*t+.45), .15*cos(t))))
        if not low:
            m.beam(d*.97+Z*4.72, d*.97+Z*5.11, .15, .15, BRASS)
            for j in range(1, 6):
                p = d.lerp(unit((k+1)*pi/3), j/6)*.98
                m.beam(p+Z*4.76, p+Z*5.045, .041, .041, GOLD)
    m.lathe(O, [(.59,.68),(.65,.68),(.72,.58),(.81,.46),(.93,.51),(.98,.48)],
            [BRASS, STONE, SEA, JADE, GOLD], 8 if low else 16)
    m.hoop(Z*.601, 1.35, .024, BRASS, n=16 if low else 48)
    if not low:
        for i in range(12):
            u = unit(tau*i/12)
            m.tube([u*.75+Z*.605, u*1.05+Z*.605, u*1.29+Z*.605], [.012,.125,.012],
                   JADE, 4, Z.cross(u), .08)
    m.build('Tinglan')
    pearl = Batch()
    pearl.ball(O, .235, AURA, 1.18, n=16)
    pearl.hoop(O, .39, .025, GOLD, X, Z, 14 if low else 32)
    pearl.hoop(O, .48, .015, LIGHT, X, (Z+Y).normalized(), 14 if low else 32)
    animate(pearl.build('Tide', Z*1.73), lambda t: (Z*(.14*sin(t)), (.1*cos(t), .12*sin(t), .48*sin(t))))


def disciple():
    """Yunxiu, a novice calling a little tide spirit into an open palm."""
    skin, hair, blue = 'FFCFAB', '242139', '40375A'
    n = 8 if low else 20
    robe = Batch()
    for sign in (-1, 1):
        p = X*.113*sign
        robe.lathe(p, [(.07,.075),(.19,.08),(.245,.09),(.46,.085)], [INK,GOLD,SEA], n)
        robe.lathe(p-Y*.045, [(0,.079),(.029,.085),(.076,.092),(.122,.06)],
                   [BRASS,INK,SEA], n, 1.55)
        robe.ball(p-Y*.177+Z*.077, .031, GOLD, .7, .5, 8)
    robe.lathe(O, [(.26,.307),(.29,.313),(.37,.287),(.7,.177),(.8,.168),
                    (1,.215),(1.064,.195),(1.118,.102),(1.196,.089)],
               [GOLD,SEA,JADE,SEA,WHITE,MINT,WHITE,skin], n, .79)
    robe.lathe(O, [(.697,.182),(.724,.184),(.781,.18),(.804,.18)],
               [GOLD,WOOD,GOLD], n, .85)
    # Crossed lapels and a patterned, tapered front panel.
    for side in (-1, 1):
        lapel = [X*side*.098+Z*1.094-Y*.06, X*side*.066+Z*1.034-Y*.154,
                 X*side*-.035+Z*.901-Y*.163, X*side*-.111+Z*.796-Y*.105]
        robe.tube(lapel, .04, SEA, 6, X, .32)
        robe.tube([p-Y*.013 for p in lapel], .008, LIGHT, 4)
    robe.tube([V((0,-.144,.698)), V((0,-.238,.37)), V((0,-.248,.27)), V((0,-.25,.188))],
              [.08,.11,.11,.004], [SEA,INK,GOLD], 4, X, .13)
    for z, y, size in ((.755,.161,.069), (.445,.239,.05)):
        robe.tube([Z*z-Y*y, Z*z-Y*(y+.026)], size, GOLD, 4, X)
        robe.tube([Z*z-Y*(y+.025), Z*z-Y*(y+.037)], size*.59, AURA, 4, X)
    robe.build('Yunxiu')
    for side in (-1, 1):
        sleeve = Batch()
        end = V((side*.367, -.134, .006 if side > 0 else -.283))
        elbow = V((side*.19, -.01, -.118 if side > 0 else -.17))
        sleeve.tube([O, elbow, end.lerp(elbow,.22), end.lerp(elbow,.16), end.lerp(elbow,.09), end],
                    [.105,.125,.177,.185,.19,.18], [WHITE, MINT, GOLD, JADE, SEA],
                    n, Z, .77)
        hand = end + V((side*.051,-.024,.087 if side > 0 else -.014))
        sleeve.tube([end, hand], [.063,.051], INK, n)
        sleeve.ball(hand, .068, skin, .62 if side > 0 else 1.2, .82)
        if not low:
            sleeve.ball(hand+Y*.047+Z*.026, .028, skin)
            for j in range(3):
                sleeve.ball(hand+V((side*.054, -.03+.03*j, .016 if side > 0 else -.06)),
                            .022, skin, 1.3, .7, 8)
        pivot = V((side*.14,0,1))
        arm = sleeve.build(f'Sleeve_{side}', pivot)
        if side > 0:
            animate(arm, lambda t: (O, (0, -.14*sin(t), .045*cos(t))))
            wisp = Batch()
            wisp.ball(O, .057, AURA, 1.3)
            wisp.hoop(O, .095, .008, GOLD, X, Z, 12 if low else 24)
            animate(wisp.build('Tide', pivot+hand+Z*.226), lambda t: (
                Z*(.078*sin(t)+.017*sin(2*t)), (.23*sin(t), 0, .65*cos(t))))
        else:
            animate(arm, lambda t: (O, (0, .046*cos(t), .067*sin(t))))
    head = Batch()
    head.ball(O, .349, skin, 1, .92, 24)
    head.ball(Y*.069+Z*.066, .385, hair, 1.015, .95, 24)
    # Crown, twisted topknot and fan-shaped hair ornament.
    bun = Y*.127+Z*.45
    head.ball(bun, .15, blue, 1.04, 1, 16)
    head.lathe(bun, [(-.077,.137),(-.053,.15),(-.018,.156)], [JADE,GOLD], n)
    head.tube([bun-X*.23, bun+X*.231], .012, GOLD, 6)
    head.ball(bun-X*.224, .036, JADE)
    for j in (-1,0,1):
        head.tube([bun-Y*.164-Z*.072,bun-Y*.16+Z*.01+X*j*.074,
                   bun-Y*.151+Z*(.115-.042*abs(j))+X*j*.113],
                  [.031,.038,.006], GOLD, 4, X, .37)
    head.ball(bun-Y*.183-Z*.032, .029, AURA)
    for side in (-1,1):
        # Locks sweep away from the forehead on both sides of a parted fringe.
        head.tube([V((-.044,-.094,.38)),V((side*.09,-.216,.303)),
                   V((side*.231,-.204,.176)),V((side*.309,-.146,.047)),
                   V((side*.31,-.193,-.195))], [.09,.121,.118,.084,.006], hair, n, X, .78)
        if not low:
            head.tube([V((side*.065,-.266,.327)),V((side*.157,-.296,.253)),
                       V((side*.224,-.282,.173))], [.006,.012,.003], blue, 5)
        # Dark irises, gold lower catchlights and arched brows.
        eye = V((side*.132,-.295,-.04))
        head.ball(eye, .045, hair, 1.46, .43, 16)
        head.ball(eye-Y*.015-Z*.025, .029, BRASS, .94, .32)
        head.ball(eye-Y*.019+Z*.021-X*.011, .014, WHITE)
        head.tube([eye-X*side*.044+Z*.106, eye+Z*.122, eye+X*side*.064+Z*.105+Y*.032],
                  [.009,.014,.004], hair, 5)
        head.ball(V((side*.196,-.249,-.114)), .044, 'ED8B73', .38, .3)
        ear = V((side*.34,.008,-.068))
        head.ball(ear,.052,skin,1.16)
        head.tube([ear-Z*.042,ear-Z*.155], .009, GOLD, 5)
        head.ball(ear-Z*.145,.027,JADE,1.5)
        if not low:
            head.hoop(ear-Z*.088,.035,.006,LIGHT, X,Z,12)
    head.tube([V((-.035,-.284,-.159)),V((0,-.281,-.174)),V((.035,-.284,-.159))],
              [.004,.008,.004], WOOD, 5)
    head.tube([V((0,-.303,.111)), V((0,-.319,.111))], .027, RED, 4, X, 1.45)
    animate(head.build('Glance', Z*1.445), lambda t: (
        O, (.04*sin(2*t), .035*cos(t), .155+.17*sin(t))))
    tails = Batch()
    for side in (-1,1):
        tails.tube([O,V((side*.18,.109,-.38)),V((side*.233,.124,-.73)),
                    V((side*.334,.231,-.993)),V((side*.42,.343,-1.108))],
                   [.081,.133,.111,.085,.012], [hair, hair, blue, hair], n)
        tails.tube([O,V((side*.29,.016,-.52)), V((side*.343,.073,-.871)),
                    V((side*.439,.15,-1.078))], [.024,.044,.036,.005], [JADE,MINT,GOLD], 4,X,.2)
    animate(tails.build('Hair_ribbons', Y*.22+Z*1.738), lambda t: (
        O, (.075+.063*sin(2*t), .09*cos(t), .112*sin(t))))


def export(path):
    scene.frame_set(0)
    status = bpy.ops.export_scene.gltf(
        filepath=str(path), export_format='GLB', export_yup=True, export_texcoords=False,
        export_vertex_color='ACTIVE', export_animations=True, export_animation_mode='ACTIVE_ACTIONS',
        export_nla_strips_merged_animation_name='Breeze-loop', export_force_sampling=True,
        export_frame_step=3, export_optimize_animation_keep_anim_object=False)
    if 'FINISHED' not in status:
        raise RuntimeError(f'Cannot export {path.name}')


def studio(kind):
    scale = 1 if kind == 'pavilion' else .31
    target = Z*(2.98 if kind == 'pavilion' else .975)
    cam = bpy.data.cameras.new('Portrait')
    cam.type = 'ORTHO'
    cam.ortho_scale = 8.3 * scale
    scene.camera = obj = bpy.data.objects.new('Portrait', cam)
    scene.collection.objects.link(obj)
    obj.location = target + V((3, -15, 5.8 if kind == 'pavilion' else 2.6))*scale
    obj.rotation_euler = (target - obj.location).to_track_quat('-Z', 'Y').to_euler()
    for name, pos, energy, color, width in [
        ('Sunrise', (-5,-6,11), 1500, (1,.81,.61), 5),
        ('Blue hour', (6,-4,6), 840, (.54,.84,1), 6),
        ('Rim', (1,5,9), 1900, (.66,.94,1), 4)]:
        light = bpy.data.lights.new(name, 'AREA')
        light.energy, light.color, light.size = energy*scale**2, color, width*scale
        obj = bpy.data.objects.new(name, light)
        scene.collection.objects.link(obj)
        obj.location = V(pos)*scale
        obj.rotation_euler = (target - obj.location).to_track_quat('-Z', 'Y').to_euler()
    scene.world = bpy.data.worlds.new('Sky')
    scene.world.color = (.37, .43, .56)
    scene.render.engine = 'CYCLES'
    scene.cycles.device = 'CPU'
    scene.cycles.samples = 5
    scene.cycles.max_bounces = 3
    scene.cycles.use_denoising = True
    scene.render.resolution_x = scene.render.resolution_y = 800
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = 'PNG'
    scene.render.filepath = '//'+kind+'.png'
    scene.view_settings.view_transform = 'AgX'
    scene.view_settings.look = 'AgX - Medium High Contrast'
    # A shadow-catching backdrop is only used for the still, never in the asset.


def preview(path):
    bpy.ops.mesh.primitive_plane_add(size=150, location=(0, 0, -.004))
    plane = bpy.context.object
    mat = bpy.data.materials.new('Backdrop')
    mat.use_nodes = True
    mat.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (.018,.045,.078,1)
    plane.data.materials.append(mat)
    scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)


def generate(kind, out):
    global low, materials, scene
    # Rebuild at each resolution. LOD removes ornament, not the animated pivots.
    for low in (True, False):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        scene = bpy.context.scene
        scene.frame_start, scene.frame_end, scene.render.fps = 0, 96, 24
        materials = finishes()
        if kind == 'pavilion':
            pavilion()
        elif kind == 'disciple':
            disciple()
        else:
            raise ValueError('unknown design')
        export(out / (kind + ('_lod.glb' if low else '.glb')))
    studio(kind)
    scene.frame_set(0)
    bpy.ops.wm.save_as_mainfile(filepath=str(out / (kind + '.blend')), compress=False)
    preview(out / (kind + '.png'))


if __name__ == '__main__':
    kind_arg, directory = sys.argv[sys.argv.index('--')+1:]
    generate(kind_arg, Path(directory))
