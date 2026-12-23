"""Shared helpers for the Proelium asset builds (see CLAUDE.md).

Blender is Z up and assets face -Y. 1 unit = 1 metre. Every asset is one mesh
with its origin at bottom-centre and materials from one shared palette.
"""
import math

import bmesh
import bpy
from mathutils import Matrix, Vector

# name -> (sRGB hex, roughness, metallic, emission strength)
PALETTE = {
    "stone": ("6f6a66", 0.95, 0.0, 0.0),
    "stone_dark": ("3d3a3b", 0.95, 0.0, 0.0),
    "sand": ("85694a", 1.0, 0.0, 0.0),
    "wood": ("6b4428", 0.85, 0.0, 0.0),
    "wood_dark": ("3e2718", 0.85, 0.0, 0.0),
    "iron": ("4a4d55", 0.45, 0.8, 0.0),
    "steel": ("b9bfc8", 0.3, 0.9, 0.0),
    "gold": ("d7a23c", 0.35, 0.9, 0.0),
    "cloth_red": ("8f2a2a", 0.9, 0.0, 0.0),
    "cloth_blue": ("2c4a7a", 0.9, 0.0, 0.0),
    "cloth_cream": ("cbbf9f", 0.9, 0.0, 0.0),
    "leather": ("7a5136", 0.7, 0.0, 0.0),
    "flame": ("ff8a2a", 0.5, 0.0, 3.0),
    "cloth_green": ("3f6136", 0.9, 0.0, 0.0),
    "cloth_black": ("26222a", 0.9, 0.0, 0.0),
    "cloth_violet": ("503671", 0.9, 0.0, 0.0),
    "skin_a": ("e0ac86", 0.75, 0.0, 0.0),
    "skin_b": ("b97a52", 0.75, 0.0, 0.0),
    "skin_c": ("70462f", 0.75, 0.0, 0.0),
}


def _linear(hex_colour):
    out = []
    for i in (0, 2, 4):
        c = int(hex_colour[i:i + 2], 16) / 255.0
        out.append(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)
    return (*out, 1.0)


def material(name):
    mat = bpy.data.materials.get(name)
    if mat:
        return mat
    colour, rough, metal, emit = PALETTE[name]
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = _linear(colour)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if emit:
        bsdf.inputs["Emission Color"].default_value = _linear(colour)
        bsdf.inputs["Emission Strength"].default_value = emit
    return mat


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


class Builder:
    """Collects primitives, then joins them into one clean mesh."""

    def __init__(self):
        self.parts = []
        self.place = Matrix.Identity(4)  ## applied to every new primitive

    def _add(self, bm, mat, loc, rot, bevel):
        if bevel:
            bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=1,
                            affect="EDGES", profile=0.5, clamp_overlap=True)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        rx, ry, rz = (math.radians(a) for a in rot)
        matrix = (Matrix.Translation(loc) @ Matrix.Rotation(rz, 4, "Z")
                  @ Matrix.Rotation(ry, 4, "Y") @ Matrix.Rotation(rx, 4, "X"))
        bm.transform(self.place @ matrix)
        mesh = bpy.data.meshes.new("part")
        bm.to_mesh(mesh)
        bm.free()
        mesh.materials.append(material(mat))
        obj = bpy.data.objects.new("part", mesh)
        bpy.context.scene.collection.objects.link(obj)
        self.parts.append(obj)

    def box(self, size, loc, mat, rot=(0, 0, 0), bevel=0.02):
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts[:])
        self._add(bm, mat, loc, rot, min(bevel, min(size) * 0.25))

    def cyl(self, radius, height, loc, mat, rot=(0, 0, 0), top=None,
            sides=10, bevel=0.0):
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, segments=sides, radius1=radius,
                              radius2=radius if top is None else top, depth=height)
        # A zero radius leaves a ring of coincident points at the tip.
        bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-5)
        self._add(bm, mat, loc, rot, bevel)

    def ball(self, radius, loc, mat, scale=(1, 1, 1), subdiv=1):
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=radius)
        bmesh.ops.scale(bm, vec=Vector(scale), verts=bm.verts[:])
        self._add(bm, mat, loc, (0, 0, 0), 0)

    def prism(self, points, depth, loc, mat, rot=(0, 0, 0), bevel=0.01):
        """A flat shape drawn in X/Z (front view) and extruded along Y."""
        bm = bmesh.new()
        verts = [bm.verts.new((x, -depth / 2, z)) for x, z in points]
        face = bm.faces.new(verts)
        out = bmesh.ops.extrude_face_region(bm, geom=[face])
        moved = [e for e in out["geom"] if isinstance(e, bmesh.types.BMVert)]
        bmesh.ops.translate(bm, vec=(0, depth, 0), verts=moved)
        self._add(bm, mat, loc, rot, bevel)

    def finish(self, name):
        """Join, put the origin at bottom-centre, clean, smooth and unwrap."""
        bpy.ops.object.select_all(action="DESELECT")
        for obj in self.parts:
            obj.select_set(True)
        bpy.context.view_layer.objects.active = self.parts[0]
        bpy.ops.object.join()
        obj = bpy.context.view_layer.objects.active
        obj.name = obj.data.name = name
        co = [v.co for v in obj.data.vertices]
        centre = Vector(((min(c.x for c in co) + max(c.x for c in co)) / 2,
                         (min(c.y for c in co) + max(c.y for c in co)) / 2,
                         min(c.z for c in co)))
        obj.data.transform(Matrix.Translation(-centre))
        bm = bmesh.new()
        bm.from_mesh(obj.data)
        bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-5)
        loose = [v for v in bm.verts if not v.link_faces]
        bmesh.ops.delete(bm, geom=loose, context="VERTS")
        bad = sum(1 for e in bm.edges if not e.is_manifold)
        bm.to_mesh(obj.data)
        bm.free()
        bpy.ops.object.shade_smooth_by_angle(angle=math.radians(35))
        mod = obj.modifiers.new("weighted", "WEIGHTED_NORMAL")
        mod.keep_sharp = True
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.01)
        bpy.ops.object.mode_set(mode="OBJECT")
        obj.data.calc_loop_triangles()
        self.parts = []
        return obj, {"tris": len(obj.data.loop_triangles),
                     "materials": len(obj.data.materials), "non_manifold": bad}


def export_glb(obj, path):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB",
                              use_selection=True, export_yup=True,
                              export_apply=True, export_cameras=False,
                              export_lights=False)


# --------------------------------------------------------------------- renders

def _look_at(obj, target):
    obj.rotation_euler = (Vector(target) - obj.location).to_track_quat("-Z", "Y").to_euler()


def render_setup(size, samples=24, transparent=False, world=(0.22, 0.22, 0.26)):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = False
    scene.render.resolution_x, scene.render.resolution_y = size
    scene.render.film_transparent = transparent
    scene.view_settings.view_transform = "Standard"
    scene.world = bpy.data.worlds.new("w")
    scene.world.use_nodes = True
    bg = scene.world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (*world, 1)
    for energy, rot, colour in ((3.0, (50, 0, -35), (1.0, 0.95, 0.85)),
                                (1.2, (65, 0, 130), (0.6, 0.7, 1.0))):
        light = bpy.data.lights.new("sun", "SUN")
        light.energy = energy
        light.color = colour
        lo = bpy.data.objects.new("sun", light)
        lo.rotation_euler = [math.radians(a) for a in rot]
        scene.collection.objects.link(lo)
    cam = bpy.data.cameras.new("cam")
    cam.type = "ORTHO"
    cam_obj = bpy.data.objects.new("cam", cam)
    scene.collection.objects.link(cam_obj)
    scene.camera = cam_obj
    return cam_obj


def shoot(cam, target, direction, scale, path):
    cam.location = Vector(target) + Vector(direction).normalized() * 20
    cam.data.ortho_scale = scale
    _look_at(cam, target)
    bpy.context.scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)
