using System.Collections.Generic;
using UnityEngine;

namespace MonkeyWar
{
    public enum Paint { Fur, Skin, Eye, Metal, Grip, Olive, Warhead, Flash, Fire, Smoke, Crate, Tracer }

    /// <summary>One simple shape in a model. Sizes are in metres.</summary>
    public struct Part
    {
        public PrimitiveType shape;
        public Paint paint;
        public Vector3 position, size, angles;

        public Part(PrimitiveType shape, Paint paint, float x, float y, float z,
            float sx, float sy, float sz, float ax = 0f, float ay = 0f, float az = 0f)
        {
            this.shape = shape;
            this.paint = paint;
            position = new Vector3(x, y, z);
            size = new Vector3(sx, sy, sz);
            angles = new Vector3(ax, ay, az);
        }
    }

    /// <summary>All models are built from basic shapes, so there are no art files to import.</summary>
    public static class Models
    {
        const PrimitiveType Ball = PrimitiveType.Sphere, Box = PrimitiveType.Cube,
            Tube = PrimitiveType.Cylinder, Pill = PrimitiveType.Capsule;

        // Feet at y = 0, facing +z.
        public static readonly Part[] MonkeyBody =
        {
            new Part(Ball, Paint.Fur, 0f, 0.62f, 0f, 0.5f, 0.64f, 0.42f),
            new Part(Ball, Paint.Skin, 0f, 0.66f, 0.1f, 0.32f, 0.42f, 0.26f),
            new Part(Ball, Paint.Fur, 0f, 1.08f, 0.04f, 0.38f, 0.38f, 0.36f),
            new Part(Ball, Paint.Skin, 0f, 1.04f, 0.15f, 0.26f, 0.22f, 0.2f),
            new Part(Ball, Paint.Skin, -0.2f, 1.1f, 0.03f, 0.05f, 0.13f, 0.12f),
            new Part(Ball, Paint.Skin, 0.2f, 1.1f, 0.03f, 0.05f, 0.13f, 0.12f),
            new Part(Ball, Paint.Eye, -0.06f, 1.12f, 0.215f, 0.045f, 0.055f, 0.04f),
            new Part(Ball, Paint.Eye, 0.06f, 1.12f, 0.215f, 0.045f, 0.055f, 0.04f)
        };

        // Hangs down from a shoulder or hip at the origin.
        public static readonly Part[] MonkeyArm =
        {
            new Part(Pill, Paint.Fur, 0f, -0.22f, 0f, 0.14f, 0.27f, 0.14f),
            new Part(Ball, Paint.Skin, 0f, -0.5f, 0f, 0.13f, 0.13f, 0.13f)
        };

        public static readonly Part[] MonkeyLeg =
        {
            new Part(Pill, Paint.Fur, 0f, -0.16f, 0f, 0.17f, 0.2f, 0.17f),
            new Part(Ball, Paint.Skin, 0f, -0.35f, 0.05f, 0.15f, 0.09f, 0.24f)
        };

        // Guns: the hand is at the origin and the barrel points along +z.
        static readonly Part[] Pistol =
        {
            new Part(Box, Paint.Grip, 0f, -0.03f, 0f, 0.03f, 0.11f, 0.045f, 12f),
            new Part(Box, Paint.Metal, 0f, 0.045f, 0.06f, 0.035f, 0.045f, 0.2f),
            new Part(Box, Paint.Grip, 0f, 0.015f, 0.06f, 0.028f, 0.02f, 0.16f),
            new Part(Tube, Paint.Grip, 0f, 0.05f, 0.165f, 0.018f, 0.01f, 0.018f, 90f),
            new Part(Box, Paint.Flash, 0f, 0.073f, 0.15f, 0.006f, 0.012f, 0.01f)
        };

        static readonly Part[] AR =
        {
            new Part(Box, Paint.Grip, 0f, -0.04f, 0f, 0.032f, 0.12f, 0.045f, 15f),
            new Part(Box, Paint.Metal, 0f, 0.05f, 0.08f, 0.045f, 0.075f, 0.32f),
            new Part(Box, Paint.Grip, 0f, 0.04f, -0.2f, 0.036f, 0.09f, 0.25f),
            new Part(Box, Paint.Grip, 0f, 0.05f, 0.33f, 0.05f, 0.06f, 0.2f),
            new Part(Tube, Paint.Metal, 0f, 0.055f, 0.5f, 0.02f, 0.09f, 0.02f, 90f),
            new Part(Box, Paint.Metal, 0f, -0.05f, 0.13f, 0.028f, 0.16f, 0.06f, -12f),
            new Part(Box, Paint.Grip, 0f, 0.105f, 0.06f, 0.015f, 0.035f, 0.14f),
            new Part(Box, Paint.Flash, 0f, 0.1f, 0.4f, 0.008f, 0.04f, 0.01f)
        };

        static readonly Part[] RPG =
        {
            new Part(Box, Paint.Grip, 0f, -0.03f, 0f, 0.032f, 0.12f, 0.045f, 12f),
            new Part(Box, Paint.Grip, 0f, -0.02f, 0.2f, 0.03f, 0.1f, 0.04f),
            new Part(Tube, Paint.Olive, 0f, 0.08f, 0.02f, 0.085f, 0.42f, 0.085f, 90f),
            new Part(Tube, Paint.Metal, 0f, 0.08f, -0.42f, 0.13f, 0.035f, 0.13f, 90f),
            new Part(Box, Paint.Metal, -0.055f, 0.13f, 0.1f, 0.02f, 0.06f, 0.05f)
        };

        // Shown in the RPG when it is loaded, and flying through the air when fired.
        public static readonly Part[] Rocket =
        {
            new Part(Tube, Paint.Metal, 0f, 0f, -0.08f, 0.05f, 0.1f, 0.05f, 90f),
            new Part(Ball, Paint.Warhead, 0f, 0f, 0.08f, 0.12f, 0.12f, 0.26f)
        };

        public static readonly Vector3 RocketInTube = new Vector3(0f, 0.08f, 0.5f);

        public static Part[] Gun(WeaponKind kind)
        {
            return kind == WeaponKind.Pistol ? Pistol : kind == WeaponKind.AR ? AR : RPG;
        }

        public static Vector3 Muzzle(WeaponKind kind)
        {
            return kind == WeaponKind.Pistol ? new Vector3(0f, 0.05f, 0.18f)
                : kind == WeaponKind.AR ? new Vector3(0f, 0.055f, 0.6f)
                : new Vector3(0f, 0.08f, 0.65f);
        }

        public static Color ColorOf(Paint paint)
        {
            switch (paint)
            {
                case Paint.Skin: return new Color(0.55f, 0.5f, 0.47f);
                case Paint.Eye: return new Color(0.95f, 0.75f, 0.15f);
                case Paint.Metal: return new Color(0.3f, 0.32f, 0.35f);
                case Paint.Grip: return new Color(0.14f, 0.14f, 0.15f);
                case Paint.Olive: return new Color(0.35f, 0.4f, 0.2f);
                case Paint.Warhead: return new Color(0.75f, 0.3f, 0.15f);
                case Paint.Flash: return new Color(1f, 0.85f, 0.3f);
                case Paint.Fire: return new Color(1f, 0.45f, 0.1f);
                case Paint.Smoke: return new Color(0.4f, 0.4f, 0.4f);
                case Paint.Crate: return new Color(0.55f, 0.42f, 0.25f);
                case Paint.Tracer: return new Color(1f, 0.95f, 0.6f);
                default: return Color.white;
            }
        }

        static readonly Color BlackFur = new Color(0.06f, 0.06f, 0.07f);
        static readonly Color WhiteFur = new Color(0.95f, 0.95f, 0.93f);

        static readonly Dictionary<PrimitiveType, Mesh> meshes = new Dictionary<PrimitiveType, Mesh>();
        static readonly Dictionary<int, Material> materials = new Dictionary<int, Material>();
        static Material template;

        /// <summary>Copies the map's own material, so its shader is always included in the build.</summary>
        public static void Setup(Material mapMaterial)
        {
            meshes.Clear();
            materials.Clear();
            template = mapMaterial;
        }

        public static Material MaterialFor(Paint paint, Team team = Team.Black)
        {
            int key = paint == Paint.Fur ? 1000 + (int)team : (int)paint;
            Material material;
            if (materials.TryGetValue(key, out material)) return material;
            Color color = paint != Paint.Fur ? ColorOf(paint) : team == Team.Black ? BlackFur : WhiteFur;
            material = new Material(template);
            material.SetColor("_Color", color);
            material.SetColor("_LineColor", new Color(color.r, color.g, color.b, 0f)); // hide the grid lines
            materials[key] = material;
            return material;
        }

        public static Mesh MeshFor(PrimitiveType shape)
        {
            Mesh mesh;
            if (meshes.TryGetValue(shape, out mesh)) return mesh;
            GameObject temporary = GameObject.CreatePrimitive(shape);
            mesh = temporary.GetComponent<MeshFilter>().sharedMesh;
            temporary.SetActive(false);
            Object.Destroy(temporary);
            meshes[shape] = mesh;
            return mesh;
        }

        /// <summary>A visible shape with no collider.</summary>
        public static MeshRenderer Shape(Transform parent, PrimitiveType shape, Paint paint, Team team = Team.Black)
        {
            var made = new GameObject(paint.ToString());
            made.transform.SetParent(parent, false);
            made.AddComponent<MeshFilter>().sharedMesh = MeshFor(shape);
            var renderer = made.AddComponent<MeshRenderer>();
            renderer.sharedMaterial = MaterialFor(paint, team);
            renderer.shadowCastingMode = UnityEngine.Rendering.ShadowCastingMode.Off;
            return renderer;
        }

        /// <summary>Builds a model. Fur pieces are added to furOut so they can change team later.</summary>
        public static Transform Build(string name, Transform parent, Vector3 position, Part[] parts,
            Team team = Team.Black, List<MeshRenderer> furOut = null)
        {
            Transform root = new GameObject(name).transform;
            root.SetParent(parent, false);
            root.localPosition = position;
            foreach (Part part in parts)
            {
                MeshRenderer renderer = Shape(root, part.shape, part.paint, team);
                Transform t = renderer.transform;
                t.localPosition = part.position;
                t.localEulerAngles = part.angles;
                t.localScale = part.size;
                if (part.paint == Paint.Fur && furOut != null) furOut.Add(renderer);
            }
            return root;
        }

        public static TextMesh Text(string name, float characterSize, Color color)
        {
            var made = new GameObject(name);
            var text = made.AddComponent<TextMesh>();
            text.font = Resources.GetBuiltinResource<Font>("LegacyRuntime.ttf");
            made.GetComponent<MeshRenderer>().sharedMaterial = text.font.material;
            text.fontSize = 64;
            text.characterSize = characterSize;
            text.anchor = TextAnchor.MiddleCenter;
            text.alignment = TextAlignment.Center;
            text.color = color;
            return text;
        }
    }
}
