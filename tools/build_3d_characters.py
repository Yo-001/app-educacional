"""Build rigged glTF 2.0 (.glb) 3D characters and food props for Godot 4."""

import io
import json
import math
import os
import struct
from typing import Callable, Dict, List, Optional, Sequence, Tuple

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MODELS_DIR = os.path.join(ROOT_DIR, "godot-app", "assets", "models")


# ---------------------------------------------------------------------------
# Quaternion & Math Helpers (XYZW convention)
# ---------------------------------------------------------------------------

def normalize_q(q: Sequence[float]) -> List[float]:
    x, y, z, w = q
    n = math.sqrt(x * x + y * y + z * z + w * w)
    if n < 1e-8:
        return [0.0, 0.0, 0.0, 1.0]
    return [x / n, y / n, z / n, w / n]


def quat_mul(a: Sequence[float], b: Sequence[float]) -> List[float]:
    ax, ay, az, aw = a
    bx, by, bz, bw = b
    return [
        aw * bx + ax * bw + ay * bz - az * by,
        aw * by - ax * bz + ay * bw + az * bx,
        aw * bz + ax * by - ay * bx + az * bw,
        aw * bw - ax * bx - ay * by - az * bz,
    ]


def euler_xyz_q(rx: float = 0.0, ry: float = 0.0, rz: float = 0.0) -> List[float]:
    cx, sx = math.cos(rx * 0.5), math.sin(rx * 0.5)
    cy, sy = math.cos(ry * 0.5), math.sin(ry * 0.5)
    cz, sz = math.cos(rz * 0.5), math.sin(rz * 0.5)
    qx = [sx, 0.0, 0.0, cx]
    qy = [0.0, sy, 0.0, cy]
    qz = [0.0, 0.0, sz, cz]
    return normalize_q(quat_mul(qz, quat_mul(qy, qx)))


def ensure_shortest_path(quats: List[List[float]]) -> List[List[float]]:
    out = [normalize_q(quats[0])]
    for i in range(1, len(quats)):
        q = normalize_q(quats[i])
        prev = out[-1]
        dot = sum(a * b for a, b in zip(prev, q))
        if dot < 0.0:
            q = [-v for v in q]
        out.append(q)
    return out


# ---------------------------------------------------------------------------
# Geometry & Skinning Builder
# ---------------------------------------------------------------------------

WeightFn = Callable[[np.ndarray], Tuple[List[int], List[float]]]


class PrimitiveGroup:
    def __init__(self, material_idx: int):
        self.material_idx = material_idx
        self.positions: List[np.ndarray] = []
        self.uvs: List[np.ndarray] = []
        self.joints: List[np.ndarray] = []
        self.weights: List[np.ndarray] = []
        self.indices: List[np.ndarray] = []
        self.vert_count = 0

    def add_mesh(
        self,
        pos: np.ndarray,
        uv: np.ndarray,
        tris: np.ndarray,
        weight_fn: Optional[WeightFn] = None,
        const_joint: int = 0,
    ) -> None:
        n = len(pos)
        j_arr = np.zeros((n, 4), dtype=np.uint16)
        w_arr = np.zeros((n, 4), dtype=np.float32)
        if weight_fn is None:
            j_arr[:, 0] = const_joint
            w_arr[:, 0] = 1.0
        else:
            for i in range(n):
                js, ws = weight_fn(pos[i])
                s = float(sum(ws))
                if s <= 1e-8:
                    js = [const_joint]
                    ws = [1.0]
                    s = 1.0
                for k in range(min(4, len(js))):
                    j_arr[i, k] = int(js[k])
                    w_arr[i, k] = float(ws[k]) / s
                # Re-normalize exact sum to 1.0
                rem = 1.0 - float(np.sum(w_arr[i]))
                w_arr[i, 0] += rem

        self.positions.append(pos.astype(np.float32))
        self.uvs.append(uv.astype(np.float32))
        self.joints.append(j_arr)
        self.weights.append(w_arr)
        self.indices.append((tris + self.vert_count).astype(np.uint32))
        self.vert_count += n

    def finalize(self, skinned: bool = True) -> Dict[str, np.ndarray]:
        pos = np.vstack(self.positions)
        uv = np.vstack(self.uvs)
        tris = np.vstack(self.indices)
        normals = compute_welded_normals(pos, tris)
        out = {
            "material": self.material_idx,
            "POSITION": pos,
            "NORMAL": normals,
            "TEXCOORD_0": uv,
            "INDICES": tris.reshape(-1),
        }
        if skinned:
            out["JOINTS_0"] = np.vstack(self.joints)
            out["WEIGHTS_0"] = np.vstack(self.weights)
        return out


def compute_welded_normals(pos: np.ndarray, tris: np.ndarray) -> np.ndarray:
    """Compute smooth area-weighted vertex normals welded across coincident positions."""
    n = len(pos)
    acc = np.zeros((n, 3), dtype=np.float64)
    p0 = pos[tris[:, 0]].astype(np.float64)
    p1 = pos[tris[:, 1]].astype(np.float64)
    p2 = pos[tris[:, 2]].astype(np.float64)
    fn = np.cross(p1 - p0, p2 - p0)
    np.add.at(acc, tris[:, 0], fn)
    np.add.at(acc, tris[:, 1], fn)
    np.add.at(acc, tris[:, 2], fn)

    # Weld across identical rounded coordinates so UV seams are silky smooth
    weld_map: Dict[Tuple[int, int, int], np.ndarray] = {}
    keys = [
        (int(round(p[0] * 10000)), int(round(p[1] * 10000)), int(round(p[2] * 10000)))
        for p in pos
    ]
    for i, k in enumerate(keys):
        if k in weld_map:
            weld_map[k] = weld_map[k] + acc[i]
        else:
            weld_map[k] = acc[i].copy()
    normals = np.zeros((n, 3), dtype=np.float32)
    for i, k in enumerate(keys):
        v = weld_map[k]
        norm = float(np.linalg.norm(v))
        if norm > 1e-10:
            normals[i] = (v / norm).astype(np.float32)
        else:
            normals[i] = np.array([0.0, 1.0, 0.0], dtype=np.float32)
    return normals


def make_grid_tris(nu: int, nv: int) -> np.ndarray:
    tris = []
    stride = nu + 1
    for j in range(nv):
        for i in range(nu):
            a = j * stride + i
            b = a + 1
            c = a + stride
            d = c + 1
            tris.append([a, c, b])
            tris.append([b, c, d])
    return np.array(tris, dtype=np.uint32)


def build_ellipsoid(
    center: Tuple[float, float, float],
    radii: Tuple[float, float, float],
    nu: int = 28,
    nv: int = 18,
    uv_rect: Tuple[float, float, float, float] = (0.0, 0.0, 1.0, 1.0),
    rot_xyz: Tuple[float, float, float] = (0.0, 0.0, 0.0),
    deform: Optional[Callable[[np.ndarray, np.ndarray, np.ndarray], Tuple[np.ndarray, np.ndarray, np.ndarray]]] = None,
) -> Tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Parametric UV ellipsoid where u=0.5 faces +Z front and v=0 is +Y top."""
    u = np.linspace(0.0, 1.0, nu + 1)
    v = np.linspace(0.0, 1.0, nv + 1)
    uu, vv = np.meshgrid(u, v)
    theta = (uu - 0.5) * 2.0 * math.pi  # theta=0 -> +Z
    phi = vv * math.pi                  # phi=0 -> +Y, phi=pi -> -Y

    x = radii[0] * np.sin(phi) * np.sin(theta)
    y = radii[1] * np.cos(phi)
    z = radii[2] * np.sin(phi) * np.cos(theta)

    if deform is not None:
        x, y, z = deform(x, y, z)

    pts = np.stack([x, y, z], axis=-1).reshape(-1, 3)
    if any(abs(a) > 1e-6 for a in rot_xyz):
        pts = rotate_points(pts, rot_xyz)
    pts += np.array(center, dtype=np.float64)

    u0, v0, u1, v1 = uv_rect
    uv_u = u0 + uu * (u1 - u0)
    uv_v = v0 + vv * (v1 - v0)
    uv = np.stack([uv_u, uv_v], axis=-1).reshape(-1, 2)
    tris = make_grid_tris(nu, nv)
    return pts, uv, tris


def build_lathe(
    profile: Sequence[Tuple[float, float]],
    nu: int = 28,
    uv_rect: Tuple[float, float, float, float] = (0.0, 0.0, 1.0, 1.0),
    center: Tuple[float, float, float] = (0.0, 0.0, 0.0),
    rot_xyz: Tuple[float, float, float] = (0.0, 0.0, 0.0),
    radius_mod: Optional[Callable[[float, float], float]] = None,
) -> Tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Lathe surface from (radius, y) profile points, top-to-bottom or bottom-to-top."""
    nv = len(profile) - 1
    u = np.linspace(0.0, 1.0, nu + 1)
    v = np.linspace(0.0, 1.0, nv + 1)
    pts_list = []
    uv_list = []
    u0, v0, u1, v1 = uv_rect

    for j, (r, y) in enumerate(profile):
        for i, ui in enumerate(u):
            ang = (ui - 0.5) * 2.0 * math.pi  # ui=0.5 -> +Z
            rr = r * (radius_mod(ui, v[j]) if radius_mod else 1.0)
            pts_list.append([rr * math.sin(ang), y, rr * math.cos(ang)])
            uv_list.append([u0 + ui * (u1 - u0), v0 + v[j] * (v1 - v0)])

    pts = np.array(pts_list, dtype=np.float64)
    if any(abs(a) > 1e-6 for a in rot_xyz):
        pts = rotate_points(pts, rot_xyz)
    pts += np.array(center, dtype=np.float64)
    uv = np.array(uv_list, dtype=np.float64)
    tris = make_grid_tris(nu, nv)
    return pts, uv, tris


def build_tube(
    path: Sequence[Tuple[float, float, float]],
    radii: Sequence[float],
    nu: int = 16,
    uv_rect: Tuple[float, float, float, float] = (0.0, 0.0, 1.0, 1.0),
    squash_x: float = 1.0,
    squash_z: float = 1.0,
) -> Tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Sweep a circular cross-section along a 3D spine path with parallel transport."""
    p = np.array(path, dtype=np.float64)
    m = len(p)
    tangents = np.zeros_like(p)
    for k in range(m):
        if k == 0:
            t = p[1] - p[0]
        elif k == m - 1:
            t = p[-1] - p[-2]
        else:
            t = p[k + 1] - p[k - 1]
        n = np.linalg.norm(t)
        tangents[k] = t / max(n, 1e-8)

    # Initial frame
    up = np.array([0.0, 0.0, 1.0]) if abs(tangents[0, 2]) < 0.9 else np.array([1.0, 0.0, 0.0])
    normal = np.cross(tangents[0], up)
    normal /= max(np.linalg.norm(normal), 1e-8)
    binorm = np.cross(tangents[0], normal)

    u = np.linspace(0.0, 1.0, nu + 1)
    u0, v0, u1, v1 = uv_rect
    pts = []
    uvs = []
    for k in range(m):
        if k > 0:
            # Parallel transport
            v_proj = normal - np.dot(normal, tangents[k]) * tangents[k]
            if np.linalg.norm(v_proj) > 1e-6:
                normal = v_proj / np.linalg.norm(v_proj)
            binorm = np.cross(tangents[k], normal)
        r = radii[k]
        vk = k / max(1, m - 1)
        for ui in u:
            ang = ui * 2.0 * math.pi
            offset = r * (squash_x * math.cos(ang) * normal + squash_z * math.sin(ang) * binorm)
            pts.append(p[k] + offset)
            uvs.append([u0 + ui * (u1 - u0), v0 + vk * (v1 - v0)])

    return np.array(pts, dtype=np.float64), np.array(uvs, dtype=np.float64), make_grid_tris(nu, m - 1)


def rotate_points(pts: np.ndarray, rot_xyz: Tuple[float, float, float]) -> np.ndarray:
    rx, ry, rz = rot_xyz
    cx, sx = math.cos(rx), math.sin(rx)
    cy, sy = math.cos(ry), math.sin(ry)
    cz, sz = math.cos(rz), math.sin(rz)
    mx = np.array([[1, 0, 0], [0, cx, -sx], [0, sx, cx]], dtype=np.float64)
    my = np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]], dtype=np.float64)
    mz = np.array([[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]], dtype=np.float64)
    mat = mz @ my @ mx
    return pts @ mat.T


# ---------------------------------------------------------------------------
# glTF 2.0 (.glb) Writer
# ---------------------------------------------------------------------------

def pad4(data: bytes, fill: bytes = b"\x00") -> bytes:
    rem = len(data) % 4
    if rem:
        return data + fill * (4 - rem)
    return data


def pil_to_png_bytes(img: Image.Image) -> bytes:
    buf = io.BytesIO()
    img.save(buf, format="PNG", optimize=True)
    return buf.getvalue()


def export_glb(
    filepath: str,
    root_name: str,
    primitives_data: List[Dict[str, np.ndarray]],
    materials_spec: List[Dict],
    textures_img: List[Image.Image],
    bones: Optional[List[Dict]] = None,
    animations: Optional[List[Dict]] = None,
) -> None:
    """Assemble and write a valid glTF 2.0 binary (.glb) file."""
    bin_chunks: List[bytes] = []
    bin_len = 0
    buffer_views: List[Dict] = []
    accessors: List[Dict] = []

    def add_buffer_view(raw: bytes, target: Optional[int] = None) -> int:
        nonlocal bin_len
        padded = pad4(raw, b"\x00")
        idx = len(buffer_views)
        bv: Dict = {"buffer": 0, "byteOffset": bin_len, "byteLength": len(raw)}
        if target is not None:
            bv["target"] = target
        buffer_views.append(bv)
        bin_chunks.append(padded)
        bin_len += len(padded)
        return idx

    def add_accessor(
        arr: np.ndarray,
        comp_type: int,
        acc_type: str,
        target: Optional[int] = None,
        with_minmax: bool = False,
    ) -> int:
        raw = arr.tobytes()
        bv_idx = add_buffer_view(raw, target=target)
        acc: Dict = {
            "bufferView": bv_idx,
            "byteOffset": 0,
            "componentType": comp_type,
            "count": int(arr.shape[0]),
            "type": acc_type,
        }
        if with_minmax:
            if arr.ndim == 1:
                acc["min"] = [float(np.min(arr))]
                acc["max"] = [float(np.max(arr))]
            else:
                acc["min"] = [float(x) for x in np.min(arr, axis=0)]
                acc["max"] = [float(x) for x in np.max(arr, axis=0)]
        idx = len(accessors)
        accessors.append(acc)
        return idx

    # Images & Textures
    images = []
    textures = []
    samplers = [{"magFilter": 9729, "minFilter": 9987, "wrapS": 10497, "wrapT": 10497}]
    for img in textures_img:
        png = pil_to_png_bytes(img)
        bv = add_buffer_view(png)
        img_idx = len(images)
        images.append({"bufferView": bv, "mimeType": "image/png"})
        textures.append({"sampler": 0, "source": img_idx})

    # Mesh Primitives
    gltf_primitives = []
    for p in primitives_data:
        pos_acc = add_accessor(p["POSITION"].astype(np.float32), 5126, "VEC3", target=34962, with_minmax=True)
        nrm_acc = add_accessor(p["NORMAL"].astype(np.float32), 5126, "VEC3", target=34962)
        uv_acc = add_accessor(p["TEXCOORD_0"].astype(np.float32), 5126, "VEC2", target=34962)
        idx_acc = add_accessor(p["INDICES"].astype(np.uint32), 5125, "SCALAR", target=34963)
        attrs = {"POSITION": pos_acc, "NORMAL": nrm_acc, "TEXCOORD_0": uv_acc}
        if "JOINTS_0" in p:
            attrs["JOINTS_0"] = add_accessor(p["JOINTS_0"].astype(np.uint16), 5123, "VEC4", target=34962)
            attrs["WEIGHTS_0"] = add_accessor(p["WEIGHTS_0"].astype(np.float32), 5126, "VEC4", target=34962)
        gltf_primitives.append(
            {"attributes": attrs, "indices": idx_acc, "material": int(p["material"]), "mode": 4}
        )

    meshes = [{"name": f"{root_name}Mesh", "primitives": gltf_primitives}]

    # Nodes & Skin
    nodes: List[Dict] = []
    skins: List[Dict] = []
    bone_name_to_node: Dict[str, int] = {}

    if bones:
        # Node 0: Scene root container, Node 1: Mesh node, Nodes 2..: Skeleton bones
        nodes.append({"name": root_name, "children": [1, 2]})
        nodes.append({"name": f"{root_name}Body", "mesh": 0, "skin": 0})
        bone_start = 2

        # Compute world rest positions for inverseBindMatrices
        world_pos: List[np.ndarray] = [np.zeros(3, dtype=np.float64)] * len(bones)
        joint_nodes: List[int] = []
        for idx, b in enumerate(bones):
            parent_idx = b["parent"]
            local_t = np.array(b["translation"], dtype=np.float64)
            if parent_idx < 0:
                world_pos[idx] = local_t
            else:
                world_pos[idx] = world_pos[parent_idx] + local_t

            node_idx = bone_start + idx
            bone_name_to_node[b["name"]] = node_idx
            joint_nodes.append(node_idx)

        # Build node dicts with children
        children_map: Dict[int, List[int]] = {i: [] for i in range(len(bones))}
        for idx, b in enumerate(bones):
            if b["parent"] >= 0:
                children_map[b["parent"]].append(bone_start + idx)

        for idx, b in enumerate(bones):
            nd: Dict = {
                "name": b["name"],
                "translation": [float(v) for v in b["translation"]],
                "rotation": [0.0, 0.0, 0.0, 1.0],
            }
            if children_map[idx]:
                nd["children"] = children_map[idx]
            nodes.append(nd)

        # Column-major MAT4 inverseBindMatrices
        ibms = np.zeros((len(bones), 16), dtype=np.float32)
        for idx, wp in enumerate(world_pos):
            m = np.eye(4, dtype=np.float32)
            m[0:3, 3] = (-wp).astype(np.float32)
            # Column-major flatten
            ibms[idx] = m.T.reshape(16)
        ibm_acc = add_accessor(ibms, 5126, "MAT4")
        skins.append(
            {
                "name": f"{root_name}Skeleton",
                "joints": joint_nodes,
                "skeleton": bone_start,
                "inverseBindMatrices": ibm_acc,
            }
        )
    else:
        nodes.append({"name": root_name, "mesh": 0})

    # Animations
    gltf_anims: List[Dict] = []
    if animations and bones:
        for anim in animations:
            samplers_gl = []
            channels_gl = []
            for track in anim["tracks"]:
                bname = track["bone"]
                if bname not in bone_name_to_node:
                    continue
                node_idx = bone_name_to_node[bname]
                times = np.array(track["times"], dtype=np.float32)
                in_acc = add_accessor(times, 5126, "SCALAR", with_minmax=True)
                path = track["path"]
                if path == "rotation":
                    vals = np.array(ensure_shortest_path(track["values"]), dtype=np.float32)
                    out_acc = add_accessor(vals, 5126, "VEC4")
                else:
                    vals = np.array(track["values"], dtype=np.float32)
                    out_acc = add_accessor(vals, 5126, "VEC3")
                samp_idx = len(samplers_gl)
                samplers_gl.append({"input": in_acc, "output": out_acc, "interpolation": "LINEAR"})
                channels_gl.append(
                    {"sampler": samp_idx, "target": {"node": node_idx, "path": path}}
                )
            if channels_gl:
                gltf_anims.append({"name": anim["name"], "samplers": samplers_gl, "channels": channels_gl})

    gltf: Dict = {
        "asset": {"version": "2.0", "generator": "app-educacional/build_3d_characters.py"},
        "scene": 0,
        "scenes": [{"name": root_name, "nodes": [0]}],
        "nodes": nodes,
        "meshes": meshes,
        "materials": materials_spec,
        "textures": textures,
        "images": images,
        "samplers": samplers,
        "bufferViews": buffer_views,
        "accessors": accessors,
        "buffers": [{"byteLength": bin_len}],
    }
    if skins:
        gltf["skins"] = skins
    if gltf_anims:
        gltf["animations"] = gltf_anims

    json_bytes = pad4(json.dumps(gltf, separators=(",", ":")).encode("utf-8"), b" ")
    bin_bytes = b"".join(bin_chunks)
    total_len = 12 + 8 + len(json_bytes) + 8 + len(bin_bytes)

    os.makedirs(os.path.dirname(filepath), exist_ok=True)
    with open(filepath, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, total_len))
        f.write(struct.pack("<II", len(json_bytes), 0x4E4F534A))
        f.write(json_bytes)
        f.write(struct.pack("<II", len(bin_bytes), 0x004E4942))
        f.write(bin_bytes)


# ---------------------------------------------------------------------------
# Procedural Texture Atlas Painters
# ---------------------------------------------------------------------------

def paint_gatuno_texture() -> Image.Image:
    """1024x1024 atlas for Gatuno: fur, tabby stripes, white patches, eyes, nose, mouth."""
    W, H = 1024, 1024
    arr = np.zeros((H, W, 3), dtype=np.float32)

    # Tile layout (2x2 quadrants of 512x512, or sub-tiles):
    # Top-left (0..512, 0..512): Head fur + forehead M-stripes + cheek stripes + white muzzle
    # Top-right (512..1024, 0..512): Body/Limb/Tail tabby fur + white chest/belly bib
    # Bottom-left (0..512, 512..1024): Left half = Glossy green eye; Right half = Pink inner ear / nose / mouth
    # Bottom-right (512..1024, 512..1024): White paws / toe shading & cream fur

    # 1. Head tile (u in [0, 0.5], v in [0, 0.5]) -> x=0..512, y=0..512
    # In head UV: u_local = x/512 (0.5 is front +Z), v_local = y/512 (0 is top, 1 is chin)
    y_idx, x_idx = np.mgrid[0:512, 0:512]
    ul = x_idx / 511.0
    vl = y_idx / 511.0
    base_orange = np.array([236.0, 150.0, 72.0])
    dark_stripe = np.array([180.0, 88.0, 28.0])
    cream_white = np.array([252.0, 245.0, 236.0])

    head = np.broadcast_to(base_orange, (512, 512, 3)).copy()
    # Soft fur micro-variation
    rng = np.random.default_rng(12)
    fur_noise = rng.normal(0.0, 5.0, (512, 512, 1))
    # Back/top slightly richer orange
    crown_shade = np.clip(1.0 - 0.15 * (vl - 0.3) ** 2, 0.85, 1.05)[..., None]
    head = head * crown_shade + fur_noise

    # Tabby stripes wrapping around back & cheeks
    stripe_wave = 0.5 + 0.5 * np.sin((vl * 18.0 + 1.8 * np.abs(ul - 0.5)) * math.pi)
    back_mask = np.clip((np.abs(ul - 0.5) - 0.14) / 0.14, 0.0, 1.0)
    forehead_mask = np.clip(1.0 - np.abs(ul - 0.5) / 0.18, 0.0, 1.0) * np.clip(1.0 - np.abs(vl - 0.28) / 0.16, 0.0, 1.0)
    # Classic tabby "M" on forehead
    m_stripes = 0.5 + 0.5 * np.cos((ul - 0.5) * 44.0 + np.abs(ul - 0.5) * 14.0 - vl * 8.0)
    stripe_amt = np.clip(back_mask * (stripe_wave ** 2.2) * 0.65 + forehead_mask * (m_stripes ** 3.0) * 0.72, 0.0, 0.8)
    head = head * (1.0 - stripe_amt[..., None]) + dark_stripe * stripe_amt[..., None]

    # Cheek stripes
    cheek_d = np.abs(vl - 0.58 - 0.12 * np.abs(ul - 0.5))
    cheek_mask = np.clip(1.0 - cheek_d / 0.035, 0.0, 1.0) * np.clip((np.abs(ul - 0.5) - 0.11) / 0.08, 0.0, 1.0) * np.clip((0.32 - np.abs(ul - 0.5)) / 0.08, 0.0, 1.0)
    head = head * (1.0 - 0.65 * cheek_mask[..., None]) + dark_stripe * (0.65 * cheek_mask[..., None])

    # White muzzle / chin / nose-bridge highlight at front (u ~ 0.5, v ~ 0.54..0.92)
    muzzle_r = np.sqrt(((ul - 0.5) / 0.15) ** 2 + ((vl - 0.66) / 0.19) ** 2)
    bridge_r = np.sqrt(((ul - 0.5) / 0.055) ** 2 + ((vl - 0.44) / 0.15) ** 2)
    white_mask = np.clip(1.0 - muzzle_r, 0.0, 1.0) ** 0.75
    white_mask = np.maximum(white_mask, (np.clip(1.0 - bridge_r, 0.0, 1.0) ** 1.1) * 0.72)
    head = head * (1.0 - white_mask[..., None]) + cream_white * white_mask[..., None]
    arr[0:512, 0:512] = np.clip(head, 0, 255)

    # 2. Body/Limb/Tail tile (x=512..1024, y=0..512)
    body = np.broadcast_to(base_orange, (512, 512, 3)).copy()
    body += rng.normal(0.0, 4.5, (512, 512, 1))
    b_stripes = (0.5 + 0.5 * np.sin((vl * 14.0 + 0.9 * np.cos(ul * math.pi * 2.0)) * math.pi)) ** 2.4
    b_mask = np.clip((np.abs(ul - 0.5) - 0.10) / 0.16, 0.0, 1.0)
    body = body * (1.0 - 0.68 * b_stripes[..., None] * b_mask[..., None]) + dark_stripe * (0.68 * b_stripes[..., None] * b_mask[..., None])
    # White chest bib + tummy (front ul ~ 0.5)
    bib_r = np.sqrt(((ul - 0.5) / 0.18) ** 2 + ((vl - 0.45) / 0.44) ** 2)
    bib_mask = np.clip(1.0 - bib_r, 0.0, 1.0) ** 0.7
    body = body * (1.0 - bib_mask[..., None]) + cream_white * bib_mask[..., None]
    arr[0:512, 512:1024] = np.clip(body, 0, 255)

    # 3. Eye tile (x=0..256, y=512..1024) - u in [0, 0.25], v in [0.5, 1.0]
    # Note: Eye ellipsoid has front at u_local = 0.5, v_local = 0.5
    ey, ex = np.mgrid[0:512, 0:256]
    eu = (ex / 255.0 - 0.5) * 2.0   # -1..1
    ev = (ey / 511.0 - 0.5) * 2.0   # -1..1
    # Concentric eye centered at (0, 0) in front hemisphere
    er = np.sqrt((eu * 1.9) ** 2 + (ev * 1.9) ** 2)
    eye = np.full((512, 256, 3), [245.0, 248.0, 245.0])  # white sclera
    # Dark outer limbal ring + emerald green iris
    iris_mask = er < 0.74
    iris_grad = np.clip((er - 0.36) / 0.38, 0.0, 1.0)
    iris_col = (
        np.array([75.0, 188.0, 86.0]) * (1.0 - iris_grad[..., None])
        + np.array([22.0, 96.0, 38.0]) * iris_grad[..., None]
    )
    # Limbal ring
    ring = np.clip(1.0 - np.abs(er - 0.71) / 0.05, 0.0, 1.0)[..., None]
    iris_col = iris_col * (1.0 - 0.75 * ring) + np.array([12.0, 42.0, 18.0]) * (0.75 * ring)
    eye[iris_mask] = iris_col[iris_mask]
    # Big dark pupil
    pupil_mask = er < 0.43
    eye[pupil_mask] = np.array([14.0, 16.0, 18.0])
    # Two bright white catchlights!
    c1 = np.sqrt((eu + 0.14) ** 2 + (ev + 0.14) ** 2) < 0.10
    c2 = np.sqrt((eu - 0.13) ** 2 + (ev - 0.12) ** 2) < 0.05
    eye[c1 | c2] = np.array([255.0, 255.0, 255.0])
    arr[512:1024, 0:256] = np.clip(eye, 0, 255)

    # 4. Pink palette tile (x=256..512, y=512..1024):
    # Top half (y=512..768): soft pink inner ear & nose gradient
    # Bottom half (y=768..1024): deep warm mouth interior & pink tongue
    arr[512:768, 256:512] = np.array([242.0, 148.0, 156.0])
    # Nose shading slightly deeper coral pink near top-center
    arr[768:896, 256:512] = np.array([145.0, 48.0, 62.0])   # mouth cavity dark rose
    arr[896:1024, 256:512] = np.array([232.0, 118.0, 132.0]) # tongue pink

    # 5. White paws & cream tail-tip tile (x=512..1024, y=512..1024)
    paws = np.broadcast_to(cream_white, (512, 512, 3)).copy()
    paws += rng.normal(0.0, 3.0, (512, 512, 1))
    # Subtle warm toe shadow near bottom
    py_idx = np.linspace(0.0, 1.0, 512)[:, None, None]
    paws = paws * (1.0 - 0.08 * py_idx)
    arr[512:1024, 512:1024] = np.clip(paws, 0, 255)

    return Image.fromarray(arr.astype(np.uint8), mode="RGB")


def paint_mia_texture() -> Image.Image:
    """1024x1024 atlas for Mia: skin/face, brown eyes, chestnut hair, pink/white gown, tiara."""
    W, H = 1024, 1024
    arr = np.zeros((H, W, 3), dtype=np.float32)
    rng = np.random.default_rng(99)

    skin = np.array([253.0, 218.0, 198.0])
    blush = np.array([246.0, 154.0, 158.0])
    lip_col = np.array([224.0, 114.0, 128.0])

    # 1. Head/Skin tile (0..512, 0..512)
    y_idx, x_idx = np.mgrid[0:512, 0:512]
    ul = x_idx / 511.0
    vl = y_idx / 511.0
    face = np.broadcast_to(skin, (512, 512, 3)).copy()
    # Rosy cheeks at u ~ 0.5 ± 0.14, v ~ 0.58
    c_l = np.sqrt(((ul - 0.63) / 0.08) ** 2 + ((vl - 0.58) / 0.07) ** 2)
    c_r = np.sqrt(((ul - 0.37) / 0.08) ** 2 + ((vl - 0.58) / 0.07) ** 2)
    blush_m = np.maximum(np.clip(1.0 - c_l, 0.0, 1.0), np.clip(1.0 - c_r, 0.0, 1.0)) ** 1.4
    face = face * (1.0 - 0.62 * blush_m[..., None]) + blush * (0.62 * blush_m[..., None])
    # Soft eyebrows at v ~ 0.35
    b_l = np.sqrt(((ul - 0.59) / 0.055) ** 2 + ((vl - 0.34) / 0.015) ** 2)
    b_r = np.sqrt(((ul - 0.41) / 0.055) ** 2 + ((vl - 0.34) / 0.015) ** 2)
    brow_m = np.clip(1.0 - np.minimum(b_l, b_r), 0.0, 1.0) ** 0.8
    face = face * (1.0 - 0.85 * brow_m[..., None]) + np.array([96.0, 56.0, 34.0]) * (0.85 * brow_m[..., None])
    # Cute rosy lips around front lower face
    lip_m = np.clip(1.0 - np.sqrt(((ul - 0.5) / 0.06) ** 2 + ((vl - 0.72) / 0.025) ** 2), 0.0, 1.0)
    face = face * (1.0 - 0.65 * lip_m[..., None]) + lip_col * (0.65 * lip_m[..., None])
    arr[0:512, 0:512] = np.clip(face, 0, 255)

    # 2. Chestnut wavy hair tile (512..1024, 0..512)
    hair_base = np.array([112.0, 66.0, 40.0])
    hair_hi = np.array([152.0, 96.0, 58.0])
    hair_lo = np.array([76.0, 42.0, 24.0])
    strands = 0.5 + 0.5 * np.sin((ul * 46.0 + 0.8 * np.sin(vl * 14.0)) * math.pi)
    hair = hair_base * (1.0 - 0.35 * strands[..., None]) + hair_hi * (0.35 * strands[..., None])
    shade = np.clip(0.85 + 0.25 * np.sin(vl * math.pi), 0.75, 1.1)[..., None]
    hair = hair * shade + hair_lo * 0.08 + rng.normal(0.0, 3.0, (512, 512, 1))
    arr[0:512, 512:1024] = np.clip(hair, 0, 255)

    # 3. Eye tile (0..256, 512..1024) - glossy brown eyes
    ey, ex = np.mgrid[0:512, 0:256]
    eu = (ex / 255.0 - 0.5) * 2.0
    ev = (ey / 511.0 - 0.5) * 2.0
    er = np.sqrt((eu * 1.9) ** 2 + (ev * 1.9) ** 2)
    eye = np.full((512, 256, 3), [250.0, 246.0, 245.0])
    iris_m = er < 0.74
    ig = np.clip((er - 0.35) / 0.39, 0.0, 1.0)
    iris_c = np.array([128.0, 74.0, 40.0]) * (1.0 - ig[..., None]) + np.array([62.0, 32.0, 16.0]) * ig[..., None]
    eye[iris_m] = iris_c[iris_m]
    eye[er < 0.41] = np.array([18.0, 12.0, 12.0])
    c1 = np.sqrt((eu + 0.14) ** 2 + (ev + 0.14) ** 2) < 0.11
    c2 = np.sqrt((eu - 0.13) ** 2 + (ev - 0.13) ** 2) < 0.05
    eye[c1 | c2] = np.array([255.0, 255.0, 255.0])
    arr[512:1024, 0:256] = np.clip(eye, 0, 255)

    # 4. Dress & Tiara tile (256..1024, 512..1024):
    # (256..512, 512..768): Neutral satin base (tinted via MiaDressMat baseColorFactor) + trim border
    satin_base = np.array([252.0, 248.0, 250.0])
    satin_deep = np.array([220.0, 216.0, 220.0])
    gold_trim = np.array([248.0, 236.0, 200.0])
    dy, dx = np.mgrid[0:256, 0:256]
    du, dv = dx / 255.0, dy / 255.0
    fold = 0.5 + 0.5 * np.sin(du * 12.0 * math.pi)
    dress_p = satin_base * (1.0 - 0.22 * fold[..., None]) + satin_deep * (0.22 * fold[..., None])
    # Hem stripe near v > 0.91
    hem = dv > 0.91
    dress_p[hem] = gold_trim
    arr[512:768, 256:512] = dress_p

    # (256..512, 768..1024): White/cream pleated underskirt & lace + mouth interior
    arr[768:896, 256:512] = np.array([250.0, 244.0, 248.0])  # white satin skirt/cuffs
    arr[896:1024, 256:512] = np.array([175.0, 62.0, 78.0])   # mouth interior / tongue

    # (512..768, 512..1024): Silver metallic tiara & lilac-pink gem
    arr[512:768, 512:768] = np.array([222.0, 226.0, 234.0])  # silver
    arr[512:768, 768:1024] = np.array([235.0, 135.0, 210.0]) # pink-lilac gem

    # (768..1024, 512..1024): Bodice front ornament (neutral satin + cream V-panel + trim)
    by, bx = np.mgrid[0:256, 0:512]
    bu, bv = bx / 511.0, by / 255.0
    bod = np.broadcast_to(satin_base, (256, 512, 3)).copy()
    cream_panel = (np.abs(bu - 0.5) < (0.14 * (1.0 - 0.5 * bv)))
    bod[cream_panel] = np.array([255.0, 252.0, 253.0])
    # Lace edge
    edge = np.abs(np.abs(bu - 0.5) - (0.14 * (1.0 - 0.5 * bv))) < 0.015
    bod[edge] = gold_trim
    arr[768:1024, 512:1024] = bod

    return Image.fromarray(arr.astype(np.uint8), mode="RGB")


# ---------------------------------------------------------------------------
# Gatuno Builder (15-bone rigged cute ginger tabby kitten)
# ---------------------------------------------------------------------------

def build_gatuno() -> None:
    bones = [
        {"name": "root", "parent": -1, "translation": [0.0, 0.0, 0.0]},
        {"name": "hips", "parent": 0, "translation": [0.0, 0.22, -0.04]},
        {"name": "spine", "parent": 1, "translation": [0.0, 0.14, 0.02]},
        {"name": "chest", "parent": 2, "translation": [0.0, 0.16, 0.04]},
        {"name": "neck", "parent": 3, "translation": [0.0, 0.14, 0.02]},
        {"name": "head", "parent": 4, "translation": [0.0, 0.16, 0.02]},
        {"name": "jaw", "parent": 5, "translation": [0.0, -0.07, 0.07]},
        {"name": "ear_L", "parent": 5, "translation": [0.17, 0.19, -0.03]},
        {"name": "ear_R", "parent": 5, "translation": [-0.17, 0.19, -0.03]},
        {"name": "shoulder_L", "parent": 3, "translation": [0.13, -0.02, 0.06]},
        {"name": "paw_L", "parent": 9, "translation": [-0.01, -0.38, 0.08]},
        {"name": "shoulder_R", "parent": 3, "translation": [-0.13, -0.02, 0.06]},
        {"name": "paw_R", "parent": 11, "translation": [0.01, -0.38, 0.08]},
        {"name": "tail_base", "parent": 1, "translation": [0.0, -0.04, -0.14]},
        {"name": "tail_tip", "parent": 13, "translation": [0.16, -0.03, -0.12]},
    ]
    B = {b["name"]: i for i, b in enumerate(bones)}

    tex = paint_gatuno_texture()
    materials = [
        {
            "name": "GatunoFur",
            "pbrMetallicRoughness": {
                "baseColorTexture": {"index": 0},
                "metallicFactor": 0.0,
                "roughnessFactor": 0.66,
            },
        },
        {
            "name": "GatunoEyes",
            "pbrMetallicRoughness": {
                "baseColorTexture": {"index": 0},
                "metallicFactor": 0.0,
                "roughnessFactor": 0.06,
            },
        },
    ]

    fur = PrimitiveGroup(0)
    eyes = PrimitiveGroup(1)

    # Weight helpers
    def torso_w(p: np.ndarray) -> Tuple[List[int], List[float]]:
        y = float(p[1])
        if y < 0.25:
            return [B["hips"], B["spine"]], [0.85, 0.15]
        if y < 0.42:
            t = (y - 0.25) / 0.17
            return [B["hips"], B["spine"], B["chest"]], [1.0 - t, 0.6, t * 0.6]
        if y < 0.58:
            t = (y - 0.42) / 0.16
            return [B["spine"], B["chest"], B["neck"]], [1.0 - t, 0.9, t * 0.35]
        t = min(1.0, (y - 0.58) / 0.14)
        return [B["chest"], B["neck"], B["head"]], [1.0 - t, 0.7, t * 0.45]

    def front_leg_w(side: str) -> WeightFn:
        sh = B[f"shoulder_{side}"]
        pw = B[f"paw_{side}"]
        ch = B["chest"]
        def fn(p: np.ndarray) -> Tuple[List[int], List[float]]:
            y = float(p[1])
            if y > 0.44:
                return [ch, sh], [0.45, 0.55]
            if y > 0.16:
                t = (0.44 - y) / 0.28
                return [sh, pw], [1.0 - 0.6 * t, 0.6 * t]
            return [sh, pw], [0.15, 0.85]
        return fn

    def tail_w(p: np.ndarray) -> Tuple[List[int], List[float]]:
        d = math.sqrt(float(p[0]) ** 2 + float(p[2] + 0.18) ** 2)
        t = min(1.0, max(0.0, (d - 0.04) / 0.22))
        return [B["tail_base"], B["tail_tip"]], [1.0 - t, t]

    # 1. Torso & sitting belly (lathe from neck y=0.68 down to floor y=0.02)
    torso_prof = [
        (0.01, 0.68),
        (0.11, 0.64),
        (0.16, 0.55),
        (0.185, 0.44),
        (0.21, 0.32),
        (0.225, 0.20),
        (0.20, 0.09),
        (0.13, 0.02),
        (0.01, 0.01),
    ]
    pts, uv, tris = build_lathe(
        torso_prof, nu=32, uv_rect=(0.51, 0.01, 0.99, 0.49), center=(0.0, 0.0, -0.02)
    )
    fur.add_mesh(pts, uv, tris, weight_fn=torso_w)

    # 2. Cute upper Head (ellipsoid with soft cheeks, open notch under muzzle for jaw)
    def head_deform(x, y, z):
        # Slightly wider cheeks below eye level, gentle muzzle protrusion in front
        cheek = np.exp(-((y + 0.05) / 0.11) ** 2) * 0.025
        muzzle = np.exp(-((x / 0.11) ** 2 + ((y + 0.055) / 0.07) ** 2)) * np.clip(z / 0.23, 0.0, 1.0) * 0.05
        # Flattened underside at chin area so jaw opens cleanly
        scale_x = 1.0 + cheek
        return x * scale_x, np.where((z > 0.11) & (y < -0.08), -0.08 + (y + 0.08) * 0.35, y), z + muzzle

    pts, uv, tris = build_ellipsoid(
        center=(0.0, 0.84, 0.07),
        radii=(0.255, 0.22, 0.225),
        nu=36,
        nv=24,
        uv_rect=(0.01, 0.01, 0.49, 0.49),
        deform=head_deform,
    )
    fur.add_mesh(pts, uv, tris, const_joint=B["head"])

    # Upper whisker pads (cute twin white muzzle puffs)
    for sx in (-0.052, 0.052):
        pts, uv, tris = build_ellipsoid(
            center=(sx, 0.785, 0.275),
            radii=(0.062, 0.044, 0.052),
            nu=18,
            nv=12,
            uv_rect=(0.55, 0.55, 0.95, 0.95),
        )
        fur.add_mesh(pts, uv, tris, const_joint=B["head"])

    # Upper dark mouth roof / palate
    pts, uv, tris = build_ellipsoid(
        center=(0.0, 0.758, 0.225),
        radii=(0.068, 0.022, 0.065),
        nu=18,
        nv=10,
        uv_rect=(0.28, 0.76, 0.46, 0.85),
    )
    fur.add_mesh(pts, uv, tris, const_joint=B["head"])

    # Cute pink nose
    pts, uv, tris = build_ellipsoid(
        center=(0.0, 0.822, 0.312),
        radii=(0.032, 0.022, 0.022),
        nu=16,
        nv=12,
        uv_rect=(0.28, 0.54, 0.46, 0.68),
    )
    fur.add_mesh(pts, uv, tris, const_joint=B["head"])

    # 3. Articulated lower JAW (chin + pink mouth floor + tongue)
    pts, uv, tris = build_ellipsoid(
        center=(0.0, 0.728, 0.215),
        radii=(0.088, 0.036, 0.095),
        nu=22,
        nv=14,
        uv_rect=(0.55, 0.55, 0.95, 0.95),
    )
    fur.add_mesh(pts, uv, tris, const_joint=B["jaw"])

    # Lower mouth dark interior on jaw
    pts, uv, tris = build_ellipsoid(
        center=(0.0, 0.746, 0.225),
        radii=(0.062, 0.018, 0.062),
        nu=18,
        nv=10,
        uv_rect=(0.28, 0.76, 0.46, 0.85),
    )
    fur.add_mesh(pts, uv, tris, const_joint=B["jaw"])

    # Cute pink tongue on jaw
    pts, uv, tris = build_ellipsoid(
        center=(0.0, 0.752, 0.245),
        radii=(0.042, 0.014, 0.048),
        nu=16,
        nv=10,
        uv_rect=(0.28, 0.89, 0.46, 0.98),
    )
    fur.add_mesh(pts, uv, tris, const_joint=B["jaw"])

    # 4. Big glossy emerald-green Eyes
    for sx in (-0.105, 0.105):
        pts, uv, tris = build_ellipsoid(
            center=(sx, 0.865, 0.258),
            radii=(0.060, 0.062, 0.045),
            nu=24,
            nv=16,
            uv_rect=(0.01, 0.51, 0.24, 0.99),
            rot_xyz=(0.0, 0.22 if sx > 0 else -0.22, 0.0),
        )
        eyes.add_mesh(pts, uv, tris, const_joint=B["head"])

    # 5. Cute Triangular Ears (ear_L & ear_R) with pink inner shells
    ear_prof = [(0.005, 0.20), (0.045, 0.14), (0.082, 0.06), (0.095, 0.0), (0.01, -0.02)]
    for side, sx, rz in [("L", 1.0, -0.34), ("R", -1.0, 0.34)]:
        pts, uv, tris = build_lathe(
            ear_prof,
            nu=20,
            uv_rect=(0.55, 0.05, 0.95, 0.45),
            center=(sx * 0.17, 0.99, 0.03),
            rot_xyz=(0.12, 0.0, rz),
            radius_mod=lambda u, v: 0.72 + 0.28 * abs(math.sin(u * math.pi)),
        )
        fur.add_mesh(pts, uv, tris, const_joint=B[f"ear_{side}"])

        # Pink inner ear scoop slightly forward
        inner_prof = [(0.004, 0.16), (0.035, 0.10), (0.058, 0.02), (0.01, -0.01)]
        pts, uv, tris = build_lathe(
            inner_prof,
            nu=16,
            uv_rect=(0.28, 0.54, 0.46, 0.72),
            center=(sx * 0.174, 0.995, 0.055),
            rot_xyz=(0.16, 0.0, rz),
            radius_mod=lambda u, v: 0.55 + 0.35 * abs(math.sin(u * math.pi)),
        )
        fur.add_mesh(pts, uv, tris, const_joint=B[f"ear_{side}"])

    # 6. Front Legs & White Paws (grounded at y = 0.0!)
    for side, sx in [("L", 1.0), ("R", -1.0)]:
        leg_path = [
            (sx * 0.13, 0.50, 0.07),
            (sx * 0.125, 0.36, 0.11),
            (sx * 0.12, 0.21, 0.14),
            (sx * 0.12, 0.09, 0.155),
        ]
        pts, uv, tris = build_tube(leg_path, [0.076, 0.068, 0.062, 0.058], nu=20, uv_rect=(0.55, 0.05, 0.95, 0.45))
        fur.add_mesh(pts, uv, tris, weight_fn=front_leg_w(side))

        # Cute white rounded paw grounded at y = 0.0 (center y=0.048, radius_y=0.048 -> bottom=0.0)
        pts, uv, tris = build_ellipsoid(
            center=(sx * 0.12, 0.048, 0.175),
            radii=(0.068, 0.048, 0.082),
            nu=22,
            nv=14,
            uv_rect=(0.55, 0.55, 0.95, 0.95),
        )
        fur.add_mesh(pts, uv, tris, const_joint=B[f"paw_{side}"])

    # 7. Sitting Hind Haunches & Hind White Paws (grounded at y = 0.0)
    for sx in (-1.0, 1.0):
        pts, uv, tris = build_ellipsoid(
            center=(sx * 0.175, 0.17, -0.04),
            radii=(0.105, 0.145, 0.145),
            nu=22,
            nv=16,
            uv_rect=(0.55, 0.05, 0.95, 0.45),
            rot_xyz=(0.18, sx * 0.18, 0.0),
        )
        fur.add_mesh(pts, uv, tris, const_joint=B["hips"])

        pts, uv, tris = build_ellipsoid(
            center=(sx * 0.21, 0.045, 0.075),
            radii=(0.066, 0.045, 0.084),
            nu=20,
            nv=14,
            uv_rect=(0.55, 0.55, 0.95, 0.95),
            rot_xyz=(0.0, sx * 0.28, 0.0),
        )
        fur.add_mesh(pts, uv, tris, const_joint=B["hips"])

    # 8. Fluffy Curled Tail (tail_base -> tail_tip)
    tail_path = [
        (0.0, 0.17, -0.17),
        (0.06, 0.14, -0.25),
        (0.14, 0.12, -0.30),
        (0.23, 0.12, -0.26),
        (0.28, 0.14, -0.17),
    ]
    pts, uv, tris = build_tube(tail_path, [0.052, 0.062, 0.068, 0.064, 0.048], nu=18, uv_rect=(0.55, 0.05, 0.95, 0.45))
    fur.add_mesh(pts, uv, tris, weight_fn=tail_w)
    pts, uv, tris = build_ellipsoid(
        center=(0.28, 0.14, -0.17),
        radii=(0.052, 0.052, 0.055),
        nu=14,
        nv=10,
        uv_rect=(0.55, 0.55, 0.95, 0.95),
    )
    fur.add_mesh(pts, uv, tris, const_joint=B["tail_tip"])

    # Animations
    t_hips = [0.0, 0.22, -0.04]
    t_head = [0.0, 0.16, 0.02]

    animations = [
        {
            "name": "idle",
            "tracks": [
                {
                    "bone": "chest",
                    "path": "rotation",
                    "times": [0.0, 1.0, 2.0],
                    "values": [euler_xyz_q(0.0, 0, 0), euler_xyz_q(0.04, 0, 0), euler_xyz_q(0.0, 0, 0)],
                },
                {
                    "bone": "head",
                    "path": "rotation",
                    "times": [0.0, 0.8, 1.6, 2.0],
                    "values": [
                        euler_xyz_q(0.0, 0.0, 0.0),
                        euler_xyz_q(-0.04, 0.06, 0.04),
                        euler_xyz_q(0.02, -0.05, -0.03),
                        euler_xyz_q(0.0, 0.0, 0.0),
                    ],
                },
                {
                    "bone": "tail_tip",
                    "path": "rotation",
                    "times": [0.0, 1.0, 2.0],
                    "values": [euler_xyz_q(0, -0.12, 0), euler_xyz_q(0, 0.18, 0), euler_xyz_q(0, -0.12, 0)],
                },
                {
                    "bone": "ear_L",
                    "path": "rotation",
                    "times": [0.0, 0.9, 1.1, 1.3, 2.0],
                    "values": [
                        euler_xyz_q(),
                        euler_xyz_q(),
                        euler_xyz_q(0.0, 0.0, -0.12),
                        euler_xyz_q(),
                        euler_xyz_q(),
                    ],
                },
            ],
        },
        {
            "name": "wait",
            "tracks": [
                {
                    "bone": "head",
                    "path": "rotation",
                    "times": [0.0, 1.2, 2.4],
                    "values": [euler_xyz_q(0.04, 0, 0.08), euler_xyz_q(0.04, 0, -0.08), euler_xyz_q(0.04, 0, 0.08)],
                },
                {
                    "bone": "tail_base",
                    "path": "rotation",
                    "times": [0.0, 1.2, 2.4],
                    "values": [euler_xyz_q(0, -0.16, 0), euler_xyz_q(0, 0.16, 0), euler_xyz_q(0, -0.16, 0)],
                },
            ],
        },
        {
            "name": "purr",
            "tracks": [
                {
                    "bone": "chest",
                    "path": "rotation",
                    "times": [0.0, 0.4, 0.8, 1.2],
                    "values": [
                        euler_xyz_q(0.02, 0, 0.02),
                        euler_xyz_q(0.07, 0, -0.02),
                        euler_xyz_q(0.02, 0, 0.02),
                        euler_xyz_q(0.02, 0, 0.02),
                    ],
                },
                {
                    "bone": "head",
                    "path": "rotation",
                    "times": [0.0, 0.6, 1.2],
                    "values": [euler_xyz_q(0.06, 0.05, 0.10), euler_xyz_q(0.04, -0.05, -0.08), euler_xyz_q(0.06, 0.05, 0.10)],
                },
                {
                    "bone": "ear_L",
                    "path": "rotation",
                    "times": [0.0, 0.6, 1.2],
                    "values": [euler_xyz_q(0.06, 0, 0), euler_xyz_q(0.12, 0, -0.06), euler_xyz_q(0.06, 0, 0)],
                },
                {
                    "bone": "ear_R",
                    "path": "rotation",
                    "times": [0.0, 0.6, 1.2],
                    "values": [euler_xyz_q(0.06, 0, 0), euler_xyz_q(0.12, 0, 0.06), euler_xyz_q(0.06, 0, 0)],
                },
            ],
        },
        {
            "name": "cheer",
            "tracks": [
                {
                    "bone": "hips",
                    "path": "translation",
                    "times": [0.0, 0.25, 0.5, 0.75, 1.0],
                    "values": [
                        t_hips,
                        [t_hips[0], t_hips[1] + 0.09, t_hips[2]],
                        t_hips,
                        [t_hips[0], t_hips[1] + 0.09, t_hips[2]],
                        t_hips,
                    ],
                },
                {
                    "bone": "shoulder_L",
                    "path": "rotation",
                    "times": [0.0, 0.25, 0.5, 0.75, 1.0],
                    "values": [
                        euler_xyz_q(-0.3, 0, 0.15),
                        euler_xyz_q(-1.15, 0, 0.35),
                        euler_xyz_q(-0.4, 0, 0.20),
                        euler_xyz_q(-1.15, 0, 0.35),
                        euler_xyz_q(-0.3, 0, 0.15),
                    ],
                },
                {
                    "bone": "shoulder_R",
                    "path": "rotation",
                    "times": [0.0, 0.25, 0.5, 0.75, 1.0],
                    "values": [
                        euler_xyz_q(-0.3, 0, -0.15),
                        euler_xyz_q(-1.15, 0, -0.35),
                        euler_xyz_q(-0.4, 0, -0.20),
                        euler_xyz_q(-1.15, 0, -0.35),
                        euler_xyz_q(-0.3, 0, -0.15),
                    ],
                },
                {
                    "bone": "head",
                    "path": "rotation",
                    "times": [0.0, 0.25, 0.5, 0.75, 1.0],
                    "values": [
                        euler_xyz_q(0.0, 0, 0),
                        euler_xyz_q(-0.14, 0, 0.06),
                        euler_xyz_q(0.0, 0, -0.06),
                        euler_xyz_q(-0.14, 0, 0.06),
                        euler_xyz_q(0.0, 0, 0),
                    ],
                },
                {
                    "bone": "jaw",
                    "path": "rotation",
                    "times": [0.0, 0.25, 0.5, 0.75, 1.0],
                    "values": [
                        euler_xyz_q(0.10, 0, 0),
                        euler_xyz_q(0.32, 0, 0),
                        euler_xyz_q(0.12, 0, 0),
                        euler_xyz_q(0.32, 0, 0),
                        euler_xyz_q(0.10, 0, 0),
                    ],
                },
            ],
        },
        {
            "name": "give_paw",
            "tracks": [
                {
                    "bone": "hips",
                    "path": "translation",
                    "times": [0.0, 0.3, 1.5, 1.8],
                    "values": [
                        t_hips,
                        [t_hips[0] + 0.035, t_hips[1] + 0.02, t_hips[2]],
                        [t_hips[0] + 0.035, t_hips[1] + 0.02, t_hips[2]],
                        t_hips,
                    ],
                },
                {
                    "bone": "hips",
                    "path": "rotation",
                    "times": [0.0, 0.3, 1.5, 1.8],
                    "values": [euler_xyz_q(), euler_xyz_q(0, 0, -0.06), euler_xyz_q(0, 0, -0.06), euler_xyz_q()],
                },
                {
                    "bone": "chest",
                    "path": "rotation",
                    "times": [0.0, 0.3, 1.5, 1.8],
                    "values": [euler_xyz_q(), euler_xyz_q(0.12, 0.14, 0.0), euler_xyz_q(0.12, 0.14, 0.0), euler_xyz_q()],
                },
                {
                    "bone": "shoulder_R",
                    "path": "rotation",
                    "times": [0.0, 0.3, 0.65, 1.0, 1.35, 1.8],
                    "values": [
                        euler_xyz_q(0.0, 0, 0),
                        euler_xyz_q(-1.35, 0.10, 0.12),
                        euler_xyz_q(-1.20, 0.10, 0.28),
                        euler_xyz_q(-1.40, 0.10, -0.05),
                        euler_xyz_q(-1.25, 0.10, 0.24),
                        euler_xyz_q(0.0, 0, 0),
                    ],
                },
                {
                    "bone": "paw_R",
                    "path": "rotation",
                    "times": [0.0, 0.3, 0.65, 1.0, 1.35, 1.8],
                    "values": [
                        euler_xyz_q(),
                        euler_xyz_q(0.30, 0, 0),
                        euler_xyz_q(0.10, 0, 0.18),
                        euler_xyz_q(0.38, 0, -0.18),
                        euler_xyz_q(0.15, 0, 0.16),
                        euler_xyz_q(),
                    ],
                },
                {
                    "bone": "head",
                    "path": "rotation",
                    "times": [0.0, 0.3, 1.5, 1.8],
                    "values": [euler_xyz_q(), euler_xyz_q(-0.08, -0.08, -0.08), euler_xyz_q(-0.08, -0.08, -0.08), euler_xyz_q()],
                },
            ],
        },
        {
            "name": "mouth_open",
            "tracks": [
                {
                    "bone": "head",
                    "path": "rotation",
                    "times": [0.0, 0.25, 0.85, 1.1],
                    "values": [euler_xyz_q(), euler_xyz_q(-0.20, 0, 0), euler_xyz_q(-0.20, 0, 0), euler_xyz_q()],
                },
                {
                    "bone": "jaw",
                    "path": "rotation",
                    "times": [0.0, 0.25, 0.85, 1.1],
                    "values": [euler_xyz_q(), euler_xyz_q(0.54, 0, 0), euler_xyz_q(0.54, 0, 0), euler_xyz_q()],
                },
                {
                    "bone": "ear_L",
                    "path": "rotation",
                    "times": [0.0, 0.25, 0.85, 1.1],
                    "values": [euler_xyz_q(), euler_xyz_q(0.14, 0, -0.08), euler_xyz_q(0.14, 0, -0.08), euler_xyz_q()],
                },
                {
                    "bone": "ear_R",
                    "path": "rotation",
                    "times": [0.0, 0.25, 0.85, 1.1],
                    "values": [euler_xyz_q(), euler_xyz_q(0.14, 0, 0.08), euler_xyz_q(0.14, 0, 0.08), euler_xyz_q()],
                },
            ],
        },
        {
            "name": "eat_chew",
            "tracks": [
                {
                    "bone": "jaw",
                    "path": "rotation",
                    "times": [0.0, 0.18, 0.36, 0.54, 0.72, 0.90, 1.08, 1.26, 1.44],
                    "values": [
                        euler_xyz_q(0.05, 0, 0),
                        euler_xyz_q(0.46, 0, 0),
                        euler_xyz_q(0.04, 0, 0),
                        euler_xyz_q(0.44, 0, 0),
                        euler_xyz_q(0.04, 0, 0),
                        euler_xyz_q(0.46, 0, 0),
                        euler_xyz_q(0.04, 0, 0),
                        euler_xyz_q(0.42, 0, 0),
                        euler_xyz_q(0.05, 0, 0),
                    ],
                },
                {
                    "bone": "head",
                    "path": "rotation",
                    "times": [0.0, 0.18, 0.36, 0.54, 0.72, 0.90, 1.08, 1.26, 1.44],
                    "values": [
                        euler_xyz_q(0.0, 0, 0),
                        euler_xyz_q(0.10, 0, 0.04),
                        euler_xyz_q(-0.06, 0, -0.04),
                        euler_xyz_q(0.10, 0, 0.04),
                        euler_xyz_q(-0.06, 0, -0.04),
                        euler_xyz_q(0.10, 0, 0.04),
                        euler_xyz_q(-0.06, 0, -0.04),
                        euler_xyz_q(0.08, 0, 0.03),
                        euler_xyz_q(0.0, 0, 0),
                    ],
                },
                {
                    "bone": "ear_L",
                    "path": "rotation",
                    "times": [0.0, 0.36, 0.72, 1.08, 1.44],
                    "values": [
                        euler_xyz_q(0, 0, 0),
                        euler_xyz_q(0.12, 0, -0.14),
                        euler_xyz_q(0.0, 0, 0.06),
                        euler_xyz_q(0.12, 0, -0.14),
                        euler_xyz_q(0, 0, 0),
                    ],
                },
                {
                    "bone": "ear_R",
                    "path": "rotation",
                    "times": [0.0, 0.36, 0.72, 1.08, 1.44],
                    "values": [
                        euler_xyz_q(0, 0, 0),
                        euler_xyz_q(0.12, 0, 0.14),
                        euler_xyz_q(0.0, 0, -0.06),
                        euler_xyz_q(0.12, 0, 0.14),
                        euler_xyz_q(0, 0, 0),
                    ],
                },
                {
                    "bone": "head",
                    "path": "translation",
                    "times": [0.0, 0.18, 0.36, 0.54, 0.72, 0.90, 1.08, 1.26, 1.44],
                    "values": [
                        t_head,
                        [t_head[0], t_head[1] - 0.015, t_head[2]],
                        [t_head[0], t_head[1] + 0.01, t_head[2]],
                        [t_head[0], t_head[1] - 0.015, t_head[2]],
                        [t_head[0], t_head[1] + 0.01, t_head[2]],
                        [t_head[0], t_head[1] - 0.015, t_head[2]],
                        [t_head[0], t_head[1] + 0.01, t_head[2]],
                        [t_head[0], t_head[1] - 0.01, t_head[2]],
                        t_head,
                    ],
                },
            ],
        },
    ]

    export_glb(
        os.path.join(MODELS_DIR, "gatuno_3d.glb"),
        "Gatuno",
        [fur.finalize(True), eyes.finalize(True)],
        materials,
        [tex],
        bones=bones,
        animations=animations,
    )


# ---------------------------------------------------------------------------
# Mia Builder (15-bone rigged cute princess)
# ---------------------------------------------------------------------------

def build_mia() -> None:
    bones = [
        {"name": "root", "parent": -1, "translation": [0.0, 0.0, 0.0]},
        {"name": "hips", "parent": 0, "translation": [0.0, 0.78, 0.0]},
        {"name": "skirt", "parent": 1, "translation": [0.0, -0.04, 0.0]},
        {"name": "spine", "parent": 1, "translation": [0.0, 0.10, 0.0]},
        {"name": "chest", "parent": 3, "translation": [0.0, 0.16, 0.0]},
        {"name": "neck", "parent": 4, "translation": [0.0, 0.14, 0.0]},
        {"name": "head", "parent": 5, "translation": [0.0, 0.20, 0.01]},
        {"name": "jaw", "parent": 6, "translation": [0.0, -0.08, 0.08]},
        {"name": "hair_back", "parent": 6, "translation": [0.0, -0.06, -0.11]},
        {"name": "shoulder_L", "parent": 4, "translation": [0.17, 0.08, 0.0]},
        {"name": "arm_L", "parent": 9, "translation": [0.09, -0.16, 0.02]},
        {"name": "hand_L", "parent": 10, "translation": [0.04, -0.18, 0.04]},
        {"name": "shoulder_R", "parent": 4, "translation": [-0.17, 0.08, 0.0]},
        {"name": "arm_R", "parent": 12, "translation": [-0.09, -0.16, 0.02]},
        {"name": "hand_R", "parent": 13, "translation": [-0.04, -0.18, 0.04]},
    ]
    B = {b["name"]: i for i, b in enumerate(bones)}

    tex = paint_mia_texture()
    materials = [
        {
            "name": "MiaMat",
            "pbrMetallicRoughness": {
                "baseColorTexture": {"index": 0},
                "metallicFactor": 0.0,
                "roughnessFactor": 0.56,
            },
        },
        {
            "name": "MiaGloss",
            "pbrMetallicRoughness": {
                "baseColorTexture": {"index": 0},
                "metallicFactor": 0.0,
                "roughnessFactor": 0.06,
            },
        },
        {
            "name": "MiaTiaraMetal",
            "pbrMetallicRoughness": {
                "baseColorTexture": {"index": 0},
                "metallicFactor": 0.85,
                "roughnessFactor": 0.22,
            },
        },
        {
            "name": "MiaDressMat",
            "pbrMetallicRoughness": {
                "baseColorTexture": {"index": 0},
                "baseColorFactor": [0.965, 0.66, 0.776, 1.0],
                "metallicFactor": 0.04,
                "roughnessFactor": 0.46,
            },
        },
    ]

    main_grp = PrimitiveGroup(0)
    gloss_grp = PrimitiveGroup(1)
    metal_grp = PrimitiveGroup(2)
    dress_grp = PrimitiveGroup(3)

    def bodice_w(p: np.ndarray) -> Tuple[List[int], List[float]]:
        y = float(p[1])
        if y < 0.84:
            return [B["hips"], B["spine"]], [0.7, 0.3]
        if y < 1.00:
            t = (y - 0.84) / 0.16
            return [B["spine"], B["chest"]], [1.0 - t, t]
        if y < 1.16:
            return [B["chest"], B["neck"]], [0.85, 0.15]
        return [B["neck"], B["head"]], [0.65, 0.35]

    def skirt_w(p: np.ndarray) -> Tuple[List[int], List[float]]:
        y = float(p[1])
        if y > 0.72:
            return [B["hips"], B["skirt"]], [0.5, 0.5]
        return [B["skirt"]], [1.0]

    def arm_w(side: str) -> WeightFn:
        sh = B[f"shoulder_{side}"]
        ar = B[f"arm_{side}"]
        ha = B[f"hand_{side}"]
        def fn(p: np.ndarray) -> Tuple[List[int], List[float]]:
            y = float(p[1])
            if y > 1.00:
                return [sh, ar], [0.75, 0.25]
            if y > 0.84:
                t = (1.00 - y) / 0.16
                return [sh, ar], [0.5 * (1.0 - t), 0.5 + 0.5 * t]
            return [ar, ha], [0.35, 0.65]
        return fn

    # 1. Layered Ballgown Skirt grounded at y = 0.0!
    # Inner white pleated underskirt
    under_prof = [
        (0.02, 0.78),
        (0.14, 0.75),
        (0.24, 0.56),
        (0.36, 0.30),
        (0.45, 0.04),
        (0.46, 0.005),
        (0.02, 0.005),
    ]
    pts, uv, tris = build_lathe(
        under_prof,
        nu=36,
        uv_rect=(0.27, 0.76, 0.48, 0.86),
        radius_mod=lambda u, v: 1.0 + 0.035 * math.cos(u * 24.0 * math.pi) * v,
    )
    main_grp.add_mesh(pts, uv, tris, weight_fn=skirt_w)

    # Outer pink scalloped overskirt draped open slightly in front
    over_prof = [
        (0.02, 0.79),
        (0.15, 0.76),
        (0.27, 0.58),
        (0.39, 0.34),
        (0.47, 0.10),
        (0.44, 0.06),
    ]
    pts, uv, tris = build_lathe(
        over_prof,
        nu=36,
        uv_rect=(0.26, 0.51, 0.49, 0.74),
        radius_mod=lambda u, v: 1.03 + 0.045 * math.sin(u * 12.0 * math.pi) * v - 0.07 * math.exp(-((u - 0.5) / 0.12) ** 2) * v,
    )
    dress_grp.add_mesh(pts, uv, tris, weight_fn=skirt_w)

    # 2. Bodice & Neck
    bodice_prof = [
        (0.02, 1.15),
        (0.13, 1.14),
        (0.155, 1.04),
        (0.13, 0.92),
        (0.115, 0.83),
        (0.145, 0.76),
        (0.02, 0.75),
    ]
    pts, uv, tris = build_lathe(bodice_prof, nu=28, uv_rect=(0.51, 0.76, 0.99, 0.99))
    dress_grp.add_mesh(pts, uv, tris, weight_fn=bodice_w)

    # Neck (skin)
    neck_prof = [(0.055, 1.27), (0.052, 1.18), (0.07, 1.13)]
    pts, uv, tris = build_lathe(neck_prof, nu=20, uv_rect=(0.05, 0.05, 0.25, 0.25))
    main_grp.add_mesh(pts, uv, tris, weight_fn=bodice_w)

    # Pink chest gem
    pts, uv, tris = build_ellipsoid(
        center=(0.0, 1.07, 0.152),
        radii=(0.024, 0.032, 0.016),
        nu=14,
        nv=10,
        uv_rect=(0.76, 0.52, 0.98, 0.73),
    )
    gloss_grp.add_mesh(pts, uv, tris, const_joint=B["chest"])

    # 3. Puff Sleeves, Arms & Hands
    for side, sx in [("L", 1.0), ("R", -1.0)]:
        # Puff sleeve
        pts, uv, tris = build_ellipsoid(
            center=(sx * 0.20, 1.10, 0.01),
            radii=(0.078, 0.082, 0.078),
            nu=20,
            nv=14,
            uv_rect=(0.27, 0.52, 0.48, 0.73),
        )
        dress_grp.add_mesh(pts, uv, tris, const_joint=B[f"shoulder_{side}"])

        # White ruffle cuff
        pts, uv, tris = build_ellipsoid(
            center=(sx * 0.23, 1.02, 0.015),
            radii=(0.058, 0.026, 0.058),
            nu=18,
            nv=10,
            uv_rect=(0.27, 0.76, 0.48, 0.86),
        )
        main_grp.add_mesh(pts, uv, tris, const_joint=B[f"shoulder_{side}"])

        # Arm tube
        arm_path = [
            (sx * 0.22, 1.03, 0.015),
            (sx * 0.26, 0.92, 0.03),
            (sx * 0.295, 0.80, 0.055),
        ]
        pts, uv, tris = build_tube(arm_path, [0.038, 0.033, 0.028], nu=16, uv_rect=(0.05, 0.05, 0.25, 0.25))
        main_grp.add_mesh(pts, uv, tris, weight_fn=arm_w(side))

        # Cute Hand + thumb
        pts, uv, tris = build_ellipsoid(
            center=(sx * 0.30, 0.77, 0.065),
            radii=(0.034, 0.044, 0.030),
            nu=16,
            nv=12,
            uv_rect=(0.05, 0.05, 0.25, 0.25),
        )
        main_grp.add_mesh(pts, uv, tris, const_joint=B[f"hand_{side}"])

    # 4. Head, Eyes, Nose, Articulated Jaw & Mouth
    def mia_head_deform(x, y, z):
        cheek = np.exp(-((y + 0.03) / 0.08) ** 2) * 0.018
        return x * (1.0 + cheek), np.where((z > 0.09) & (y < -0.09), -0.09 + (y + 0.09) * 0.35, y), z

    pts, uv, tris = build_ellipsoid(
        center=(0.0, 1.40, 0.02),
        radii=(0.205, 0.215, 0.195),
        nu=36,
        nv=24,
        uv_rect=(0.01, 0.01, 0.49, 0.49),
        deform=mia_head_deform,
    )
    main_grp.add_mesh(pts, uv, tris, const_joint=B["head"])

    # Cute ears on head
    for sx in (-1.0, 1.0):
        pts, uv, tris = build_ellipsoid(
            center=(sx * 0.205, 1.38, 0.01),
            radii=(0.028, 0.044, 0.028),
            nu=14,
            nv=10,
            uv_rect=(0.05, 0.05, 0.25, 0.25),
        )
        main_grp.add_mesh(pts, uv, tris, const_joint=B["head"])

    # Small cute nose
    pts, uv, tris = build_ellipsoid(
        center=(0.0, 1.365, 0.215),
        radii=(0.020, 0.018, 0.022),
        nu=14,
        nv=10,
        uv_rect=(0.05, 0.05, 0.25, 0.25),
    )
    main_grp.add_mesh(pts, uv, tris, const_joint=B["head"])

    # Glossy big brown eyes
    for sx in (-0.078, 0.078):
        pts, uv, tris = build_ellipsoid(
            center=(sx, 1.415, 0.185),
            radii=(0.044, 0.048, 0.032),
            nu=22,
            nv=16,
            uv_rect=(0.01, 0.51, 0.24, 0.99),
            rot_xyz=(0.0, 0.18 if sx > 0 else -0.18, 0.0),
        )
        gloss_grp.add_mesh(pts, uv, tris, const_joint=B["head"])

    # Mouth interior & articulated jaw chin for lip-sync
    pts, uv, tris = build_ellipsoid(
        center=(0.0, 1.312, 0.175),
        radii=(0.046, 0.014, 0.040),
        nu=16,
        nv=10,
        uv_rect=(0.27, 0.90, 0.48, 0.98),
    )
    main_grp.add_mesh(pts, uv, tris, const_joint=B["head"])

    # Lower jaw chin + lip
    pts, uv, tris = build_ellipsoid(
        center=(0.0, 1.278, 0.155),
        radii=(0.075, 0.038, 0.072),
        nu=20,
        nv=12,
        uv_rect=(0.05, 0.05, 0.25, 0.25),
    )
    main_grp.add_mesh(pts, uv, tris, const_joint=B["jaw"])

    pts, uv, tris = build_ellipsoid(
        center=(0.0, 1.300, 0.175),
        radii=(0.042, 0.014, 0.038),
        nu=16,
        nv=10,
        uv_rect=(0.27, 0.90, 0.48, 0.98),
    )
    main_grp.add_mesh(pts, uv, tris, const_joint=B["jaw"])

    # 5. Wavy Chestnut Hair (crown/bangs on head + long wavy locks on hair_back)
    # Crown hair cap
    pts, uv, tris = build_ellipsoid(
        center=(0.0, 1.44, -0.005),
        radii=(0.222, 0.215, 0.212),
        nu=30,
        nv=20,
        uv_rect=(0.51, 0.01, 0.99, 0.49),
        deform=lambda x, y, z: (x, np.where((z > 0.07) & (y < 0.08), 0.08 + 0.25 * (y - 0.08), y), z),
    )
    main_grp.add_mesh(pts, uv, tris, const_joint=B["head"])

    # Side sweeping bangs
    for sx in (-1.0, 1.0):
        bang_path = [
            (sx * 0.03, 1.62, 0.13),
            (sx * 0.14, 1.56, 0.14),
            (sx * 0.21, 1.44, 0.09),
            (sx * 0.22, 1.30, 0.02),
        ]
        pts, uv, tris = build_tube(bang_path, [0.052, 0.068, 0.062, 0.048], nu=16, uv_rect=(0.51, 0.01, 0.99, 0.49))
        main_grp.add_mesh(pts, uv, tris, const_joint=B["head"])

    # Long wavy hair locks behind shoulders (hair_back)
    for ox in (-0.16, -0.08, 0.0, 0.08, 0.16):
        lock_path = [
            (ox * 0.85, 1.42, -0.14),
            (ox * 1.15, 1.24, -0.18),
            (ox * 1.30 + (0.02 if ox >= 0 else -0.02), 1.06, -0.15),
            (ox * 1.35, 0.88, -0.17),
            (ox * 1.25, 0.74, -0.13),
        ]
        pts, uv, tris = build_tube(lock_path, [0.072, 0.085, 0.088, 0.078, 0.045], nu=16, uv_rect=(0.51, 0.01, 0.99, 0.49))
        main_grp.add_mesh(pts, uv, tris, const_joint=B["hair_back"])

    # 6. Silver-and-Pink Tiara (head, total height ~1.79)
    tiara_arc = [
        (-0.11, 1.63, 0.05),
        (-0.06, 1.66, 0.09),
        (0.0, 1.675, 0.105),
        (0.06, 1.66, 0.09),
        (0.11, 1.63, 0.05),
    ]
    pts, uv, tris = build_tube(tiara_arc, [0.014, 0.018, 0.022, 0.018, 0.014], nu=12, uv_rect=(0.52, 0.52, 0.73, 0.73))
    metal_grp.add_mesh(pts, uv, tris, const_joint=B["head"])

    # Tiara peaks (center peak reaching y ~ 1.79)
    for px, py, pz, h in [(-0.055, 1.67, 0.09, 0.06), (0.0, 1.68, 0.105, 0.105), (0.055, 1.67, 0.09, 0.06)]:
        peak_prof = [(0.004, py + h), (0.016, py + h * 0.45), (0.022, py), (0.004, py)]
        pts, uv, tris = build_lathe(peak_prof, nu=12, uv_rect=(0.52, 0.52, 0.73, 0.73), center=(px, 0.0, pz))
        metal_grp.add_mesh(pts, uv, tris, const_joint=B["head"])

    # Pink tiara centerpiece gem
    pts, uv, tris = build_ellipsoid(
        center=(0.0, 1.715, 0.115),
        radii=(0.020, 0.028, 0.014),
        nu=14,
        nv=10,
        uv_rect=(0.76, 0.52, 0.98, 0.73),
    )
    gloss_grp.add_mesh(pts, uv, tris, const_joint=B["head"])

    # Animations
    t_hips = [0.0, 0.78, 0.0]

    animations = [
        {
            "name": "idle",
            "tracks": [
                {
                    "bone": "chest",
                    "path": "rotation",
                    "times": [0.0, 1.2, 2.4],
                    "values": [euler_xyz_q(0.0, 0, 0), euler_xyz_q(0.03, 0, 0), euler_xyz_q(0.0, 0, 0)],
                },
                {
                    "bone": "head",
                    "path": "rotation",
                    "times": [0.0, 1.2, 2.4],
                    "values": [euler_xyz_q(0.0, 0.03, 0.03), euler_xyz_q(-0.02, -0.03, -0.03), euler_xyz_q(0.0, 0.03, 0.03)],
                },
                {
                    "bone": "hair_back",
                    "path": "rotation",
                    "times": [0.0, 1.2, 2.4],
                    "values": [euler_xyz_q(0.02, 0, 0.02), euler_xyz_q(0.06, 0, -0.02), euler_xyz_q(0.02, 0, 0.02)],
                },
                {
                    "bone": "shoulder_L",
                    "path": "rotation",
                    "times": [0.0, 1.2, 2.4],
                    "values": [euler_xyz_q(-0.08, 0, 0.08), euler_xyz_q(-0.14, 0, 0.12), euler_xyz_q(-0.08, 0, 0.08)],
                },
                {
                    "bone": "shoulder_R",
                    "path": "rotation",
                    "times": [0.0, 1.2, 2.4],
                    "values": [euler_xyz_q(-0.08, 0, -0.08), euler_xyz_q(-0.14, 0, -0.12), euler_xyz_q(-0.08, 0, -0.08)],
                },
            ],
        },
        {
            "name": "talking",
            "tracks": [
                {
                    "bone": "head",
                    "path": "rotation",
                    "times": [0.0, 0.4, 0.8, 1.2, 1.6],
                    "values": [
                        euler_xyz_q(0.0, 0.0, 0.0),
                        euler_xyz_q(0.08, 0.06, 0.04),
                        euler_xyz_q(-0.04, -0.05, -0.03),
                        euler_xyz_q(0.06, 0.04, 0.02),
                        euler_xyz_q(0.0, 0.0, 0.0),
                    ],
                },
                {
                    "bone": "jaw",
                    "path": "rotation",
                    "times": [0.0, 0.2, 0.4, 0.6, 0.8, 1.0, 1.2, 1.4, 1.6],
                    "values": [
                        euler_xyz_q(0.04, 0, 0),
                        euler_xyz_q(0.32, 0, 0),
                        euler_xyz_q(0.06, 0, 0),
                        euler_xyz_q(0.28, 0, 0),
                        euler_xyz_q(0.04, 0, 0),
                        euler_xyz_q(0.34, 0, 0),
                        euler_xyz_q(0.08, 0, 0),
                        euler_xyz_q(0.24, 0, 0),
                        euler_xyz_q(0.04, 0, 0),
                    ],
                },
                {
                    "bone": "shoulder_R",
                    "path": "rotation",
                    "times": [0.0, 0.5, 1.1, 1.6],
                    "values": [
                        euler_xyz_q(-0.25, 0, -0.15),
                        euler_xyz_q(-0.65, -0.15, -0.32),
                        euler_xyz_q(-0.45, 0.0, -0.22),
                        euler_xyz_q(-0.25, 0, -0.15),
                    ],
                },
                {
                    "bone": "arm_R",
                    "path": "rotation",
                    "times": [0.0, 0.5, 1.1, 1.6],
                    "values": [
                        euler_xyz_q(-0.35, 0, 0),
                        euler_xyz_q(-0.85, 0.15, -0.10),
                        euler_xyz_q(-0.60, 0.0, 0.0),
                        euler_xyz_q(-0.35, 0, 0),
                    ],
                },
                {
                    "bone": "shoulder_L",
                    "path": "rotation",
                    "times": [0.0, 0.8, 1.6],
                    "values": [
                        euler_xyz_q(-0.20, 0, 0.10),
                        euler_xyz_q(-0.45, 0.10, 0.20),
                        euler_xyz_q(-0.20, 0, 0.10),
                    ],
                },
                {
                    "bone": "arm_L",
                    "path": "rotation",
                    "times": [0.0, 0.8, 1.6],
                    "values": [
                        euler_xyz_q(-0.45, 0, -0.25),
                        euler_xyz_q(-0.75, 0, -0.35),
                        euler_xyz_q(-0.45, 0, -0.25),
                    ],
                },
            ],
        },
        {
            "name": "wait",
            "tracks": [
                {
                    "bone": "head",
                    "path": "rotation",
                    "times": [0.0, 1.2, 2.4],
                    "values": [euler_xyz_q(0.04, 0, 0.09), euler_xyz_q(0.04, 0, -0.07), euler_xyz_q(0.04, 0, 0.09)],
                },
                {
                    "bone": "shoulder_L",
                    "path": "rotation",
                    "times": [0.0, 1.2, 2.4],
                    "values": [euler_xyz_q(-0.35, 0, 0.12), euler_xyz_q(-0.40, 0, 0.16), euler_xyz_q(-0.35, 0, 0.12)],
                },
                {
                    "bone": "arm_L",
                    "path": "rotation",
                    "times": [0.0, 1.2, 2.4],
                    "values": [euler_xyz_q(-0.70, 0, -0.32), euler_xyz_q(-0.78, 0, -0.35), euler_xyz_q(-0.70, 0, -0.32)],
                },
            ],
        },
        {
            "name": "cheer",
            "tracks": [
                {
                    "bone": "hips",
                    "path": "translation",
                    "times": [0.0, 0.28, 0.56, 0.84, 1.12],
                    "values": [
                        t_hips,
                        [t_hips[0], t_hips[1] + 0.09, t_hips[2]],
                        t_hips,
                        [t_hips[0], t_hips[1] + 0.09, t_hips[2]],
                        t_hips,
                    ],
                },
                {
                    "bone": "shoulder_L",
                    "path": "rotation",
                    "times": [0.0, 0.28, 0.56, 0.84, 1.12],
                    "values": [
                        euler_xyz_q(-0.3, 0, 0.25),
                        euler_xyz_q(-1.6, 0, 0.65),
                        euler_xyz_q(-0.6, 0, 0.35),
                        euler_xyz_q(-1.6, 0, 0.65),
                        euler_xyz_q(-0.3, 0, 0.25),
                    ],
                },
                {
                    "bone": "shoulder_R",
                    "path": "rotation",
                    "times": [0.0, 0.28, 0.56, 0.84, 1.12],
                    "values": [
                        euler_xyz_q(-0.3, 0, -0.25),
                        euler_xyz_q(-1.6, 0, -0.65),
                        euler_xyz_q(-0.6, 0, -0.35),
                        euler_xyz_q(-1.6, 0, -0.65),
                        euler_xyz_q(-0.3, 0, -0.25),
                    ],
                },
                {
                    "bone": "head",
                    "path": "rotation",
                    "times": [0.0, 0.28, 0.56, 0.84, 1.12],
                    "values": [
                        euler_xyz_q(0, 0, 0),
                        euler_xyz_q(-0.12, 0, 0.06),
                        euler_xyz_q(0, 0, -0.06),
                        euler_xyz_q(-0.12, 0, 0.06),
                        euler_xyz_q(0, 0, 0),
                    ],
                },
                {
                    "bone": "hair_back",
                    "path": "rotation",
                    "times": [0.0, 0.28, 0.56, 0.84, 1.12],
                    "values": [
                        euler_xyz_q(0.05, 0, 0),
                        euler_xyz_q(0.24, 0, 0),
                        euler_xyz_q(0.05, 0, 0),
                        euler_xyz_q(0.24, 0, 0),
                        euler_xyz_q(0.05, 0, 0),
                    ],
                },
            ],
        },
    ]

    export_glb(
        os.path.join(MODELS_DIR, "mia_3d.glb"),
        "Mia",
        [main_grp.finalize(True), gloss_grp.finalize(True), metal_grp.finalize(True), dress_grp.finalize(True)],
        materials,
        [tex],
        bones=bones,
        animations=animations,
    )


# ---------------------------------------------------------------------------
# 4 Stylized 3D Food Props (~0.6 units diameter, centered around (0,0,0))
# ---------------------------------------------------------------------------

def build_food_fish() -> None:
    """Cute blue-silver fish (~0.60 units long)."""
    # 512x512 texture: blue back -> silver belly + subtle scales + eye tile
    arr = np.zeros((512, 512, 3), dtype=np.float32)
    y_idx, x_idx = np.mgrid[0:512, 0:512]
    ul, vl = x_idx / 511.0, y_idx / 511.0
    blue_top = np.array([62.0, 148.0, 224.0])
    silver_bot = np.array([224.0, 236.0, 246.0])
    grad = np.clip((vl - 0.18) / 0.65, 0.0, 1.0)[..., None]
    scales = 0.5 + 0.5 * np.sin(ul * 40.0 * math.pi) * np.sin(vl * 32.0 * math.pi)
    body_tex = blue_top * (1.0 - grad) + silver_bot * grad - 12.0 * scales[..., None]
    arr[0:512, 0:256] = np.clip(body_tex[:, 0:256], 0, 255)
    # Fin tile (256..512, 0..256)
    arr[0:256, 256:512] = np.array([110.0, 185.0, 238.0])
    # Eye tile (256..512, 256..512)
    ey, ex = np.mgrid[0:256, 0:256]
    er = np.sqrt(((ex / 127.5) - 1.0) ** 2 + ((ey / 127.5) - 1.0) ** 2) * 1.8
    eye = np.full((256, 256, 3), 248.0)
    eye[er < 0.72] = np.array([20.0, 32.0, 48.0])
    c = np.sqrt(((ex / 127.5) - 0.88) ** 2 + ((ey / 127.5) - 0.88) ** 2) < 0.14
    eye[c] = np.array([255.0, 255.0, 255.0])
    arr[256:512, 256:512] = eye

    tex = Image.fromarray(arr.astype(np.uint8), mode="RGB")
    mats = [
        {"name": "FishBody", "pbrMetallicRoughness": {"baseColorTexture": {"index": 0}, "metallicFactor": 0.15, "roughnessFactor": 0.45}},
        {"name": "FishEye", "pbrMetallicRoughness": {"baseColorTexture": {"index": 0}, "metallicFactor": 0.0, "roughnessFactor": 0.12}},
    ]
    g_body = PrimitiveGroup(0)
    g_eye = PrimitiveGroup(1)

    # Plump fish body along X (-0.22..+0.24)
    pts, uv, tris = build_ellipsoid(
        center=(0.03, 0.0, 0.0),
        radii=(0.24, 0.11, 0.075),
        nu=28,
        nv=18,
        uv_rect=(0.01, 0.01, 0.48, 0.98),
        deform=lambda x, y, z: (x, y * (1.0 - 0.45 * np.clip(-x / 0.24, 0.0, 1.0)), z * (1.0 - 0.4 * np.clip(-x / 0.24, 0.0, 1.0))),
    )
    g_body.add_mesh(pts, uv, tris)

    # Forked tail fin at -X (-0.20..-0.32)
    for dy, rz in [(0.055, -0.45), (-0.055, 0.45)]:
        pts, uv, tris = build_ellipsoid(
            center=(-0.24, dy, 0.0),
            radii=(0.085, 0.045, 0.014),
            nu=14,
            nv=10,
            uv_rect=(0.54, 0.04, 0.96, 0.46),
            rot_xyz=(0.0, 0.0, rz),
        )
        g_body.add_mesh(pts, uv, tris)

    # Dorsal & pectoral fins
    pts, uv, tris = build_ellipsoid(
        center=(0.02, 0.125, 0.0),
        radii=(0.085, 0.045, 0.012),
        nu=14,
        nv=10,
        uv_rect=(0.54, 0.04, 0.96, 0.46),
        rot_xyz=(0.0, 0.0, 0.25),
    )
    g_body.add_mesh(pts, uv, tris)
    for sz in (-1.0, 1.0):
        pts, uv, tris = build_ellipsoid(
            center=(0.06, -0.02, sz * 0.075),
            radii=(0.055, 0.028, 0.012),
            nu=12,
            nv=8,
            uv_rect=(0.54, 0.04, 0.96, 0.46),
            rot_xyz=(0.0, sz * 0.45, -0.25),
        )
        g_body.add_mesh(pts, uv, tris)

    # Cute big fish eyes on +X head
    for sz in (-1.0, 1.0):
        pts, uv, tris = build_ellipsoid(
            center=(0.17, 0.025, sz * 0.052),
            radii=(0.028, 0.028, 0.018),
            nu=16,
            nv=12,
            uv_rect=(0.52, 0.52, 0.98, 0.98),
        )
        g_eye.add_mesh(pts, uv, tris)

    export_glb(
        os.path.join(MODELS_DIR, "food_fish.glb"),
        "FoodFish",
        [g_body.finalize(False), g_eye.finalize(False)],
        mats,
        [tex],
    )


def build_food_tuna() -> None:
    """Open tuna can with pink tuna (~0.56 diameter)."""
    arr = np.zeros((512, 512, 3), dtype=np.float32)
    # Top-left: silver brushed metal; Top-right: cute blue/red label; Bottom-left: flaky pink tuna
    arr[0:256, 0:256] = np.array([208.0, 214.0, 222.0])
    # Label band
    ly, lx = np.mgrid[0:256, 0:256]
    label = np.full((256, 256, 3), [52.0, 128.0, 205.0])
    label[ly < 45] = np.array([224.0, 72.0, 86.0])
    label[ly > 210] = np.array([240.0, 202.0, 96.0])
    arr[0:256, 256:512] = label
    # Flaky pink tuna
    rng = np.random.default_rng(33)
    tuna = np.full((256, 256, 3), [242.0, 148.0, 154.0]) + rng.normal(0.0, 14.0, (256, 256, 1))
    arr[256:512, 0:256] = np.clip(tuna, 0, 255)
    arr[256:512, 256:512] = np.array([228.0, 232.0, 238.0])

    tex = Image.fromarray(arr.astype(np.uint8), mode="RGB")
    mats = [
        {"name": "CanMetal", "pbrMetallicRoughness": {"baseColorTexture": {"index": 0}, "metallicFactor": 0.78, "roughnessFactor": 0.28}},
        {"name": "CanLabel", "pbrMetallicRoughness": {"baseColorTexture": {"index": 0}, "metallicFactor": 0.0, "roughnessFactor": 0.58}},
        {"name": "TunaMeat", "pbrMetallicRoughness": {"baseColorTexture": {"index": 0}, "metallicFactor": 0.0, "roughnessFactor": 0.72}},
    ]
    g_metal = PrimitiveGroup(0)
    g_label = PrimitiveGroup(1)
    g_tuna = PrimitiveGroup(2)

    # Can outer rim & bottom
    can_prof = [
        (0.24, 0.09),
        (0.26, 0.09),
        (0.26, 0.075),
        (0.255, -0.085),
        (0.24, -0.095),
        (0.01, -0.095),
    ]
    pts, uv, tris = build_lathe(can_prof, nu=32, uv_rect=(0.04, 0.04, 0.46, 0.46))
    g_metal.add_mesh(pts, uv, tris)

    # Label band around can wall
    lbl_prof = [(0.262, 0.068), (0.262, -0.075)]
    pts, uv, tris = build_lathe(lbl_prof, nu=32, uv_rect=(0.51, 0.02, 0.98, 0.48))
    g_label.add_mesh(pts, uv, tris)

    # Peeled-back metal lid tilted up at -Z edge
    pts, uv, tris = build_ellipsoid(
        center=(0.0, 0.16, -0.22),
        radii=(0.22, 0.010, 0.20),
        nu=24,
        nv=10,
        uv_rect=(0.04, 0.04, 0.46, 0.46),
        rot_xyz=(-0.78, 0.0, 0.0),
    )
    g_metal.add_mesh(pts, uv, tris)

    # Pink flaky tuna mound inside can
    pts, uv, tris = build_ellipsoid(
        center=(0.0, 0.055, 0.0),
        radii=(0.23, 0.045, 0.23),
        nu=24,
        nv=14,
        uv_rect=(0.04, 0.54, 0.46, 0.96),
        deform=lambda x, y, z: (x, y + 0.012 * np.sin(x * 38.0) * np.cos(z * 38.0), z),
    )
    g_tuna.add_mesh(pts, uv, tris)

    export_glb(
        os.path.join(MODELS_DIR, "food_tuna.glb"),
        "FoodTuna",
        [g_metal.finalize(False), g_label.finalize(False), g_tuna.finalize(False)],
        mats,
        [tex],
    )


def build_food_treat() -> None:
    """Golden fish-shaped biscuit treat (~0.58 units)."""
    rng = np.random.default_rng(55)
    y_idx, x_idx = np.mgrid[0:512, 0:512]
    ul, vl = x_idx / 511.0, y_idx / 511.0
    golden = np.full((512, 512, 3), [228.0, 168.0, 74.0])
    edge_bake = np.clip((np.abs(vl - 0.5) * 2.0) ** 2.0, 0.0, 1.0)[..., None]
    golden = golden * (1.0 - 0.28 * edge_bake) + np.array([178.0, 108.0, 38.0]) * (0.28 * edge_bake)
    golden += rng.normal(0.0, 8.0, (512, 512, 1))
    # Tiny sesame specks
    specks = rng.random((512, 512)) > 0.992
    golden[specks] = np.array([252.0, 236.0, 198.0])

    tex = Image.fromarray(np.clip(golden, 0, 255).astype(np.uint8), mode="RGB")
    mats = [
        {"name": "Biscuit", "pbrMetallicRoughness": {"baseColorTexture": {"index": 0}, "metallicFactor": 0.0, "roughnessFactor": 0.75}},
    ]
    g = PrimitiveGroup(0)

    # Fish-shaped biscuit body
    pts, uv, tris = build_ellipsoid(
        center=(0.04, 0.0, 0.0),
        radii=(0.22, 0.055, 0.125),
        nu=28,
        nv=16,
        uv_rect=(0.02, 0.02, 0.98, 0.98),
    )
    g.add_mesh(pts, uv, tris)

    # Fish tail biscuit lobes
    for dz, ry in [(0.065, -0.45), (-0.065, 0.45)]:
        pts, uv, tris = build_ellipsoid(
            center=(-0.21, 0.0, dz),
            radii=(0.085, 0.042, 0.055),
            nu=16,
            nv=10,
            uv_rect=(0.02, 0.02, 0.98, 0.98),
            rot_xyz=(0.0, ry, 0.0),
        )
        g.add_mesh(pts, uv, tris)

    export_glb(os.path.join(MODELS_DIR, "food_treat.glb"), "FoodTreat", [g.finalize(False)], mats, [tex])


def build_food_milk() -> None:
    """Cute pastel ceramic milk bowl (~0.58 diameter)."""
    arr = np.zeros((512, 512, 3), dtype=np.float32)
    # Top half: pastel sky-pink/mint ceramic bowl with cute paw motif
    y_idx, x_idx = np.mgrid[0:256, 0:512]
    ul, vl = x_idx / 511.0, y_idx / 255.0
    bowl = np.full((256, 512, 3), [172.0, 218.0, 245.0])
    # Soft rim stripe
    bowl[vl < 0.14] = np.array([248.0, 192.0, 212.0])
    # Cute white paw emblem on front (ul ~ 0.5, vl ~ 0.55)
    pad = np.sqrt(((ul - 0.5) / 0.045) ** 2 + ((vl - 0.60) / 0.14) ** 2) < 1.0
    bowl[pad] = np.array([255.0, 250.0, 252.0])
    for ox, oy in [(-0.045, 0.38), (-0.015, 0.32), (0.015, 0.32), (0.045, 0.38)]:
        toe = np.sqrt(((ul - (0.5 + ox)) / 0.016) ** 2 + ((vl - oy) / 0.06) ** 2) < 1.0
        bowl[toe] = np.array([255.0, 250.0, 252.0])
    arr[0:256, 0:512] = bowl
    # Bottom half: creamy warm milk
    arr[256:512, 0:512] = np.array([253.0, 249.0, 240.0])

    tex = Image.fromarray(arr.astype(np.uint8), mode="RGB")
    mats = [
        {"name": "BowlCeramic", "pbrMetallicRoughness": {"baseColorTexture": {"index": 0}, "metallicFactor": 0.0, "roughnessFactor": 0.30}},
        {"name": "MilkLiquid", "pbrMetallicRoughness": {"baseColorTexture": {"index": 0}, "metallicFactor": 0.0, "roughnessFactor": 0.14}},
    ]
    g_bowl = PrimitiveGroup(0)
    g_milk = PrimitiveGroup(1)

    bowl_prof = [
        (0.245, 0.085),
        (0.285, 0.085),
        (0.290, 0.065),
        (0.255, -0.055),
        (0.215, -0.095),
        (0.01, -0.095),
    ]
    pts, uv, tris = build_lathe(bowl_prof, nu=32, uv_rect=(0.01, 0.02, 0.99, 0.48))
    g_bowl.add_mesh(pts, uv, tris)

    # Creamy milk surface inside bowl
    pts, uv, tris = build_ellipsoid(
        center=(0.0, 0.042, 0.0),
        radii=(0.245, 0.022, 0.245),
        nu=28,
        nv=12,
        uv_rect=(0.05, 0.55, 0.95, 0.95),
    )
    g_milk.add_mesh(pts, uv, tris)

    export_glb(
        os.path.join(MODELS_DIR, "food_milk.glb"),
        "FoodMilk",
        [g_bowl.finalize(False), g_milk.finalize(False)],
        mats,
        [tex],
    )


def main() -> None:
    os.makedirs(MODELS_DIR, exist_ok=True)
    build_gatuno()
    build_mia()
    build_food_fish()
    build_food_tuna()
    build_food_treat()
    build_food_milk()
    for fname in [
        "gatuno_3d.glb",
        "mia_3d.glb",
        "food_fish.glb",
        "food_tuna.glb",
        "food_treat.glb",
        "food_milk.glb",
    ]:
        p = os.path.join(MODELS_DIR, fname)
        print(f"Generated {p} ({os.path.getsize(p)} bytes)")


if __name__ == "__main__":
    main()
