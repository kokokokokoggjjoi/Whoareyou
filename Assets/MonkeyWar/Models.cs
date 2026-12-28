using System.Collections.Generic;
using UnityEngine;

namespace MonkeyWar
{
    public enum Paint { Metal, Grip, Olive, Warhead, Flash, Fire, Smoke, Crate, Tracer }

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

    /// <summary>Guns, crates and effects, built from basic shapes. The apes are the game's own model: see ApeRig.</summary>
    public static class Models
    {
        const PrimitiveType Ball = PrimitiveType.Sphere, Box = PrimitiveType.Cube,
            Tube = PrimitiveType.Cylinder;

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

        static readonly Dictionary<PrimitiveType, Mesh> meshes = new Dictionary<PrimitiveType, Mesh>();
        static readonly Dictionary<Paint, Material> materials = new Dictionary<Paint, Material>();
        static Material template;

        /// <summary>Copies a material the game already uses, so its shader is always included in the build.</summary>
        public static void Setup(Material gameMaterial)
        {
            meshes.Clear();
            materials.Clear();
            template = gameMaterial;
        }

        public static Material MaterialFor(Paint paint)
        {
            Material material;
            if (materials.TryGetValue(paint, out material)) return material;
            material = new Material(template) { name = paint.ToString(), mainTexture = Texture2D.whiteTexture };
            material.SetColor("_Color", ColorOf(paint));
            materials[paint] = material;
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
        public static MeshRenderer Shape(Transform parent, PrimitiveType shape, Paint paint)
        {
            var made = new GameObject(paint.ToString());
            made.transform.SetParent(parent, false);
            made.AddComponent<MeshFilter>().sharedMesh = MeshFor(shape);
            var renderer = made.AddComponent<MeshRenderer>();
            renderer.sharedMaterial = MaterialFor(paint);
            renderer.shadowCastingMode = UnityEngine.Rendering.ShadowCastingMode.Off;
            return renderer;
        }

        /// <summary>Builds a model from its parts.</summary>
        public static Transform Build(string name, Transform parent, Vector3 position, Part[] parts)
        {
            Transform root = new GameObject(name).transform;
            root.SetParent(parent, false);
            root.localPosition = position;
            foreach (Part part in parts)
            {
                MeshRenderer renderer = Shape(root, part.shape, part.paint);
                Transform t = renderer.transform;
                t.localPosition = part.position;
                t.localEulerAngles = part.angles;
                t.localScale = part.size;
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
